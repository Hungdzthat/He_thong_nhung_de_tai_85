library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity knn_core is
    generic (
        MAX_SAMPLES : integer := 32
    );
    port (
        clk            : in  std_logic;
        resetn         : in  std_logic;
        wr_sample_en   : in  std_logic;
        load_idx       : in  std_logic_vector(4 downto 0);
        load_feat      : in  std_logic_vector(31 downto 0);
        load_label     : in  std_logic_vector(3 downto 0);
        start_pulse    : in  std_logic;
        k_mode         : in  std_logic;
        num_samples    : in  std_logic_vector(5 downto 0);
        query_feat     : in  std_logic_vector(31 downto 0);
        busy           : out std_logic;
        done           : out std_logic;
        fsm_state_out  : out std_logic_vector(3 downto 0);
        latency_cycles : out std_logic_vector(7 downto 0);
        pred_class     : out std_logic_vector(3 downto 0);
        top1_label     : out std_logic_vector(3 downto 0);
        top2_label     : out std_logic_vector(3 downto 0);
        top3_label     : out std_logic_vector(3 downto 0);
        nearest_idx    : out std_logic_vector(4 downto 0);
        min_dist1      : out std_logic_vector(10 downto 0);
        min_dist2      : out std_logic_vector(10 downto 0);
        min_dist3      : out std_logic_vector(10 downto 0)
    );
end entity knn_core;

architecture rtl of knn_core is

    type sample_ram_t is array (0 to MAX_SAMPLES - 1) of std_logic_vector(35 downto 0);
    signal sample_ram : sample_ram_t := (others => (others => '0'));
    attribute ram_style : string;
    attribute ram_style of sample_ram : signal is "block";

    signal ram_addr  : unsigned(4 downto 0);
    signal ram_rdata : std_logic_vector(35 downto 0) := (others => '0');

    type fsm_t is (S_IDLE, S_PRIME, S_SCAN, S_FLUSH, S_VOTE);
    signal state : fsm_t := S_IDLE;

    signal q_reg       : std_logic_vector(31 downto 0) := (others => '0');
    signal k_reg       : std_logic := '0';
    signal n_reg       : unsigned(5 downto 0) := to_unsigned(32, 6);
    signal rd_ptr      : unsigned(4 downto 0) := (others => '0');
    signal issue_idx   : unsigned(5 downto 0) := (others => '0');
    signal lat_cnt     : unsigned(7 downto 0) := (others => '0');

    signal pipe_valid  : std_logic := '0';
    signal dist_pipe   : unsigned(10 downto 0) := (others => '0');
    signal label_pipe  : std_logic_vector(3 downto 0) := (others => '0');
    signal idx_pipe    : unsigned(4 downto 0) := (others => '0');

    constant DIST_MAX  : unsigned(10 downto 0) := to_unsigned(2047, 11);
    signal d1, d2, d3  : unsigned(10 downto 0) := DIST_MAX;
    signal l1, l2, l3  : std_logic_vector(3 downto 0) := (others => '0');
    signal idx1        : unsigned(4 downto 0) := (others => '0');

    signal busy_r      : std_logic := '0';
    signal done_r      : std_logic := '0';
    signal pred_r      : std_logic_vector(3 downto 0) := (others => '0');
    signal lat_out_r   : unsigned(7 downto 0) := (others => '0');
    signal res_l1_r    : std_logic_vector(3 downto 0) := (others => '0');
    signal res_l2_r    : std_logic_vector(3 downto 0) := (others => '0');
    signal res_l3_r    : std_logic_vector(3 downto 0) := (others => '0');
    signal res_idx1_r  : unsigned(4 downto 0) := (others => '0');
    signal res_d1_r    : unsigned(10 downto 0) := (others => '0');
    signal res_d2_r    : unsigned(10 downto 0) := (others => '0');
    signal res_d3_r    : unsigned(10 downto 0) := (others => '0');

    signal dist_curr   : unsigned(10 downto 0);
    signal label_curr  : std_logic_vector(3 downto 0);

begin

    ram_addr <= unsigned(load_idx) when (wr_sample_en = '1' and state = S_IDLE) else rd_ptr;

    p_bram : process(clk)
    begin
        if rising_edge(clk) then
            if wr_sample_en = '1' and state = S_IDLE then
                sample_ram(to_integer(unsigned(load_idx))) <= load_label & load_feat;
            end if;
            ram_rdata <= sample_ram(to_integer(ram_addr));
        end if;
    end process p_bram;

    p_manhattan : process(q_reg, ram_rdata)
        variable q0, q1, q2, q3 : signed(9 downto 0);
        variable s0, s1, s2, s3 : signed(9 downto 0);
        variable df0, df1, df2, df3 : signed(9 downto 0);
        variable ab0, ab1, ab2, ab3 : unsigned(10 downto 0);
    begin
        q0 := resize(signed(q_reg(7 downto 0)),   10);
        q1 := resize(signed(q_reg(15 downto 8)),  10);
        q2 := resize(signed(q_reg(23 downto 16)), 10);
        q3 := resize(signed(q_reg(31 downto 24)), 10);

        s0 := resize(signed(ram_rdata(7 downto 0)),   10);
        s1 := resize(signed(ram_rdata(15 downto 8)),  10);
        s2 := resize(signed(ram_rdata(23 downto 16)), 10);
        s3 := resize(signed(ram_rdata(31 downto 24)), 10);

        df0 := q0 - s0;
        df1 := q1 - s1;
        df2 := q2 - s2;
        df3 := q3 - s3;

        if df0 < 0 then ab0 := resize(unsigned(-df0), 11); else ab0 := resize(unsigned(df0), 11); end if;
        if df1 < 0 then ab1 := resize(unsigned(-df1), 11); else ab1 := resize(unsigned(df1), 11); end if;
        if df2 < 0 then ab2 := resize(unsigned(-df2), 11); else ab2 := resize(unsigned(df2), 11); end if;
        if df3 < 0 then ab3 := resize(unsigned(-df3), 11); else ab3 := resize(unsigned(df3), 11); end if;

        dist_curr  <= ab0 + ab1 + ab2 + ab3;
        label_curr <= ram_rdata(35 downto 32);
    end process p_manhattan;

    p_fsm : process(clk)
        variable eff_n : unsigned(5 downto 0);
    begin
        if rising_edge(clk) then
            if resetn = '0' then
                state      <= S_IDLE;
                q_reg      <= (others => '0');
                k_reg      <= '0';
                n_reg      <= to_unsigned(MAX_SAMPLES, 6);
                rd_ptr     <= (others => '0');
                issue_idx  <= (others => '0');
                lat_cnt    <= (others => '0');
                pipe_valid <= '0';
                dist_pipe  <= (others => '0');
                label_pipe <= (others => '0');
                idx_pipe   <= (others => '0');
                d1         <= DIST_MAX;
                d2         <= DIST_MAX;
                d3         <= DIST_MAX;
                l1         <= (others => '0');
                l2         <= (others => '0');
                l3         <= (others => '0');
                idx1       <= (others => '0');
                busy_r     <= '0';
                done_r     <= '0';
                pred_r     <= (others => '0');
                lat_out_r  <= (others => '0');
                res_l1_r   <= (others => '0');
                res_l2_r   <= (others => '0');
                res_l3_r   <= (others => '0');
                res_idx1_r <= (others => '0');
                res_d1_r   <= (others => '0');
                res_d2_r   <= (others => '0');
                res_d3_r   <= (others => '0');
            else
                case state is
                    when S_IDLE =>
                        rd_ptr     <= (others => '0');
                        pipe_valid <= '0';
                        if start_pulse = '1' then
                            if unsigned(num_samples) = 0 or unsigned(num_samples) > to_unsigned(MAX_SAMPLES, 6) then
                                eff_n := to_unsigned(MAX_SAMPLES, 6);
                            else
                                eff_n := unsigned(num_samples);
                            end if;
                            q_reg      <= query_feat;
                            k_reg      <= k_mode;
                            n_reg      <= eff_n;
                            rd_ptr     <= (others => '0');
                            issue_idx  <= (others => '0');
                            lat_cnt    <= (others => '0');
                            pipe_valid <= '0';
                            d1         <= DIST_MAX;
                            d2         <= DIST_MAX;
                            d3         <= DIST_MAX;
                            l1         <= (others => '0');
                            l2         <= (others => '0');
                            l3         <= (others => '0');
                            idx1       <= (others => '0');
                            busy_r     <= '1';
                            done_r     <= '0';
                            state      <= S_PRIME;
                        end if;

                    when S_PRIME =>
                        lat_cnt    <= lat_cnt + 1;
                        pipe_valid <= '0';
                        if n_reg > 1 then
                            rd_ptr <= to_unsigned(1, 5);
                        else
                            rd_ptr <= (others => '0');
                        end if;
                        issue_idx <= (others => '0');
                        state     <= S_SCAN;

                    when S_SCAN =>
                        lat_cnt <= lat_cnt + 1;

                        dist_pipe  <= dist_curr;
                        label_pipe <= label_curr;
                        idx_pipe   <= issue_idx(4 downto 0);
                        pipe_valid <= '1';

                        if pipe_valid = '1' then
                            if dist_pipe < d1 then
                                d3   <= d2;
                                l3   <= l2;
                                d2   <= d1;
                                l2   <= l1;
                                d1   <= dist_pipe;
                                l1   <= label_pipe;
                                idx1 <= idx_pipe;
                            elsif dist_pipe < d2 then
                                d3 <= d2;
                                l3 <= l2;
                                d2 <= dist_pipe;
                                l2 <= label_pipe;
                            elsif dist_pipe < d3 then
                                d3 <= dist_pipe;
                                l3 <= label_pipe;
                            end if;
                        end if;

                        if rd_ptr < to_unsigned(MAX_SAMPLES - 1, 5) then
                            rd_ptr <= rd_ptr + 1;
                        end if;

                        if issue_idx + 1 >= n_reg then
                            state <= S_FLUSH;
                        else
                            issue_idx <= issue_idx + 1;
                        end if;

                    when S_FLUSH =>
                        lat_cnt    <= lat_cnt + 1;
                        pipe_valid <= '0';
                        if pipe_valid = '1' then
                            if dist_pipe < d1 then
                                d3   <= d2;
                                l3   <= l2;
                                d2   <= d1;
                                l2   <= l1;
                                d1   <= dist_pipe;
                                l1   <= label_pipe;
                                idx1 <= idx_pipe;
                            elsif dist_pipe < d2 then
                                d3 <= d2;
                                l3 <= l2;
                                d2 <= dist_pipe;
                                l2 <= label_pipe;
                            elsif dist_pipe < d3 then
                                d3 <= dist_pipe;
                                l3 <= label_pipe;
                            end if;
                        end if;
                        state <= S_VOTE;

                    when S_VOTE =>
                        if k_reg = '0' then
                            pred_r <= l1;
                        else
                            if l2 = l3 then
                                pred_r <= l2;
                            else
                                pred_r <= l1;
                            end if;
                        end if;
                        res_l1_r   <= l1;
                        res_l2_r   <= l2;
                        res_l3_r   <= l3;
                        res_idx1_r <= idx1;
                        res_d1_r   <= d1;
                        res_d2_r   <= d2;
                        res_d3_r   <= d3;
                        lat_out_r  <= lat_cnt + 1;
                        busy_r     <= '0';
                        done_r     <= '1';
                        rd_ptr     <= (others => '0');
                        state      <= S_IDLE;
                end case;
            end if;
        end if;
    end process p_fsm;

    busy           <= busy_r;
    done           <= done_r;
    latency_cycles <= std_logic_vector(lat_out_r);
    pred_class     <= pred_r;
    top1_label     <= res_l1_r;
    top2_label     <= res_l2_r;
    top3_label     <= res_l3_r;
    nearest_idx    <= std_logic_vector(res_idx1_r);
    min_dist1      <= std_logic_vector(res_d1_r);
    min_dist2      <= std_logic_vector(res_d2_r);
    min_dist3      <= std_logic_vector(res_d3_r);

    with state select fsm_state_out <=
        x"0" when S_IDLE,
        x"1" when S_PRIME,
        x"2" when S_SCAN,
        x"3" when S_FLUSH,
        x"4" when S_VOTE;

end architecture rtl;
