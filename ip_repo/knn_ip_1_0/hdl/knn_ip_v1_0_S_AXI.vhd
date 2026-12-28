library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity knn_ip_v1_0_S_AXI is
    generic (
        MAX_SAMPLES        : integer := 32;
        C_S_AXI_DATA_WIDTH : integer := 32;
        C_S_AXI_ADDR_WIDTH : integer := 5
    );
    port (
        S_AXI_ACLK    : in  std_logic;
        S_AXI_ARESETN : in  std_logic;
        S_AXI_AWADDR  : in  std_logic_vector(C_S_AXI_ADDR_WIDTH-1 downto 0);
        S_AXI_AWPROT  : in  std_logic_vector(2 downto 0);
        S_AXI_AWVALID : in  std_logic;
        S_AXI_AWREADY : out std_logic;
        S_AXI_WDATA   : in  std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
        S_AXI_WSTRB   : in  std_logic_vector((C_S_AXI_DATA_WIDTH/8)-1 downto 0);
        S_AXI_WVALID  : in  std_logic;
        S_AXI_WREADY  : out std_logic;
        S_AXI_BRESP   : out std_logic_vector(1 downto 0);
        S_AXI_BVALID  : out std_logic;
        S_AXI_BREADY  : in  std_logic;
        S_AXI_ARADDR  : in  std_logic_vector(C_S_AXI_ADDR_WIDTH-1 downto 0);
        S_AXI_ARPROT  : in  std_logic_vector(2 downto 0);
        S_AXI_ARVALID : in  std_logic;
        S_AXI_ARREADY : out std_logic;
        S_AXI_RDATA   : out std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
        S_AXI_RRESP   : out std_logic_vector(1 downto 0);
        S_AXI_RVALID  : out std_logic;
        S_AXI_RREADY  : in  std_logic
    );
end entity knn_ip_v1_0_S_AXI;

architecture arch_imp of knn_ip_v1_0_S_AXI is

    signal axi_awaddr  : std_logic_vector(C_S_AXI_ADDR_WIDTH-1 downto 0);
    signal axi_awready : std_logic;
    signal axi_wready  : std_logic;
    signal axi_bresp   : std_logic_vector(1 downto 0);
    signal axi_bvalid  : std_logic;
    signal axi_araddr  : std_logic_vector(C_S_AXI_ADDR_WIDTH-1 downto 0);
    signal axi_arready : std_logic;
    signal axi_rdata   : std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
    signal axi_rresp   : std_logic_vector(1 downto 0);
    signal axi_rvalid  : std_logic;

    constant ADDR_LSB          : integer := (C_S_AXI_DATA_WIDTH / 32) + 1;
    constant OPT_MEM_ADDR_BITS : integer := 2;

    signal reg_ctrl       : std_logic_vector(31 downto 0) := x"00002000";
    signal reg_load_idx   : std_logic_vector(31 downto 0) := (others => '0');
    signal reg_load_feat  : std_logic_vector(31 downto 0) := (others => '0');
    signal reg_load_label : std_logic_vector(31 downto 0) := (others => '0');
    signal reg_query_feat : std_logic_vector(31 downto 0) := (others => '0');

    signal start_pulse    : std_logic := '0';
    signal wr_sample_en   : std_logic := '0';

    signal core_busy      : std_logic;
    signal core_done      : std_logic;
    signal core_fsm       : std_logic_vector(3 downto 0);
    signal core_latency   : std_logic_vector(7 downto 0);
    signal core_pred      : std_logic_vector(3 downto 0);
    signal core_l1        : std_logic_vector(3 downto 0);
    signal core_l2        : std_logic_vector(3 downto 0);
    signal core_l3        : std_logic_vector(3 downto 0);
    signal core_idx1      : std_logic_vector(4 downto 0);
    signal core_d1        : std_logic_vector(10 downto 0);
    signal core_d2        : std_logic_vector(10 downto 0);
    signal core_d3        : std_logic_vector(10 downto 0);

    signal slv_reg_rden   : std_logic;
    signal slv_reg_wren   : std_logic;
    signal reg_data_out   : std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
    signal aw_en          : std_logic;

    component knn_core is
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
    end component knn_core;

begin

    S_AXI_AWREADY <= axi_awready;
    S_AXI_WREADY  <= axi_wready;
    S_AXI_BRESP   <= axi_bresp;
    S_AXI_BVALID  <= axi_bvalid;
    S_AXI_ARREADY <= axi_arready;
    S_AXI_RDATA   <= axi_rdata;
    S_AXI_RRESP   <= axi_rresp;
    S_AXI_RVALID  <= axi_rvalid;

    process (S_AXI_ACLK)
    begin
        if rising_edge(S_AXI_ACLK) then
            if S_AXI_ARESETN = '0' then
                axi_awready <= '0';
                aw_en       <= '1';
            else
                if (axi_awready = '0' and S_AXI_AWVALID = '1' and S_AXI_WVALID = '1' and aw_en = '1') then
                    axi_awready <= '1';
                    aw_en       <= '0';
                elsif (S_AXI_BREADY = '1' and axi_bvalid = '1') then
                    aw_en       <= '1';
                    axi_awready <= '0';
                else
                    axi_awready <= '0';
                end if;
            end if;
        end if;
    end process;

    process (S_AXI_ACLK)
    begin
        if rising_edge(S_AXI_ACLK) then
            if S_AXI_ARESETN = '0' then
                axi_awaddr <= (others => '0');
            else
                if (axi_awready = '0' and S_AXI_AWVALID = '1' and S_AXI_WVALID = '1' and aw_en = '1') then
                    axi_awaddr <= S_AXI_AWADDR;
                end if;
            end if;
        end if;
    end process;

    process (S_AXI_ACLK)
    begin
        if rising_edge(S_AXI_ACLK) then
            if S_AXI_ARESETN = '0' then
                axi_wready <= '0';
            else
                if (axi_wready = '0' and S_AXI_WVALID = '1' and S_AXI_AWVALID = '1' and aw_en = '1') then
                    axi_wready <= '1';
                else
                    axi_wready <= '0';
                end if;
            end if;
        end if;
    end process;

    slv_reg_wren <= axi_wready and S_AXI_WVALID and axi_awready and S_AXI_AWVALID;

    process (S_AXI_ACLK)
        variable loc_addr : std_logic_vector(OPT_MEM_ADDR_BITS downto 0);
    begin
        if rising_edge(S_AXI_ACLK) then
            if S_AXI_ARESETN = '0' then
                reg_ctrl       <= x"00002000";
                reg_load_idx   <= (others => '0');
                reg_load_feat  <= (others => '0');
                reg_load_label <= (others => '0');
                reg_query_feat <= (others => '0');
                start_pulse    <= '0';
                wr_sample_en   <= '0';
            else
                start_pulse  <= '0';
                wr_sample_en <= '0';

                loc_addr := axi_awaddr(ADDR_LSB + OPT_MEM_ADDR_BITS downto ADDR_LSB);
                if slv_reg_wren = '1' then
                    case loc_addr is
                        when "000" =>
                            for byte_index in 0 to (C_S_AXI_DATA_WIDTH/8 - 1) loop
                                if S_AXI_WSTRB(byte_index) = '1' then
                                    reg_ctrl(byte_index*8+7 downto byte_index*8) <= S_AXI_WDATA(byte_index*8+7 downto byte_index*8);
                                end if;
                            end loop;
                            if S_AXI_WSTRB(0) = '1' then
                                start_pulse  <= S_AXI_WDATA(0);
                                wr_sample_en <= S_AXI_WDATA(2);
                                reg_ctrl(0)  <= '0';
                                reg_ctrl(2)  <= '0';
                            end if;

                        when "010" =>
                            for byte_index in 0 to (C_S_AXI_DATA_WIDTH/8 - 1) loop
                                if S_AXI_WSTRB(byte_index) = '1' then
                                    reg_load_idx(byte_index*8+7 downto byte_index*8) <= S_AXI_WDATA(byte_index*8+7 downto byte_index*8);
                                end if;
                            end loop;

                        when "011" =>
                            for byte_index in 0 to (C_S_AXI_DATA_WIDTH/8 - 1) loop
                                if S_AXI_WSTRB(byte_index) = '1' then
                                    reg_load_feat(byte_index*8+7 downto byte_index*8) <= S_AXI_WDATA(byte_index*8+7 downto byte_index*8);
                                end if;
                            end loop;

                        when "100" =>
                            for byte_index in 0 to (C_S_AXI_DATA_WIDTH/8 - 1) loop
                                if S_AXI_WSTRB(byte_index) = '1' then
                                    reg_load_label(byte_index*8+7 downto byte_index*8) <= S_AXI_WDATA(byte_index*8+7 downto byte_index*8);
                                end if;
                            end loop;

                        when "101" =>
                            for byte_index in 0 to (C_S_AXI_DATA_WIDTH/8 - 1) loop
                                if S_AXI_WSTRB(byte_index) = '1' then
                                    reg_query_feat(byte_index*8+7 downto byte_index*8) <= S_AXI_WDATA(byte_index*8+7 downto byte_index*8);
                                end if;
                            end loop;

                        when others =>
                            null;
                    end case;
                end if;
            end if;
        end if;
    end process;

    process (S_AXI_ACLK)
    begin
        if rising_edge(S_AXI_ACLK) then
            if S_AXI_ARESETN = '0' then
                axi_bvalid <= '0';
                axi_bresp  <= "00";
            else
                if (axi_awready = '1' and S_AXI_AWVALID = '1' and axi_wready = '1' and S_AXI_WVALID = '1' and axi_bvalid = '0') then
                    axi_bvalid <= '1';
                    axi_bresp  <= "00";
                elsif (S_AXI_BREADY = '1' and axi_bvalid = '1') then
                    axi_bvalid <= '0';
                end if;
            end if;
        end if;
    end process;

    process (S_AXI_ACLK)
    begin
        if rising_edge(S_AXI_ACLK) then
            if S_AXI_ARESETN = '0' then
                axi_arready <= '0';
                axi_araddr  <= (others => '1');
            else
                if (axi_arready = '0' and S_AXI_ARVALID = '1') then
                    axi_arready <= '1';
                    axi_araddr  <= S_AXI_ARADDR;
                else
                    axi_arready <= '0';
                end if;
            end if;
        end if;
    end process;

    process (S_AXI_ACLK)
    begin
        if rising_edge(S_AXI_ACLK) then
            if S_AXI_ARESETN = '0' then
                axi_rvalid <= '0';
                axi_rresp  <= "00";
            else
                if (axi_arready = '1' and S_AXI_ARVALID = '1' and axi_rvalid = '0') then
                    axi_rvalid <= '1';
                    axi_rresp  <= "00";
                elsif (axi_rvalid = '1' and S_AXI_RREADY = '1') then
                    axi_rvalid <= '0';
                end if;
            end if;
        end if;
    end process;

    slv_reg_rden <= axi_arready and S_AXI_ARVALID and (not axi_rvalid);

    process (reg_ctrl, reg_load_idx, reg_load_feat, reg_load_label, reg_query_feat,
             core_busy, core_done, core_fsm, core_latency,
             core_pred, core_l1, core_l2, core_l3, core_idx1,
             core_d1, core_d2, core_d3, axi_araddr)
        variable loc_addr : std_logic_vector(OPT_MEM_ADDR_BITS downto 0);
    begin
        loc_addr := axi_araddr(ADDR_LSB + OPT_MEM_ADDR_BITS downto ADDR_LSB);
        case loc_addr is
            when "000" =>
                reg_data_out <= reg_ctrl;
            when "001" =>
                reg_data_out <= x"0000" & core_latency & core_fsm & "00" & core_done & core_busy;
            when "010" =>
                reg_data_out <= reg_load_idx;
            when "011" =>
                reg_data_out <= reg_load_feat;
            when "100" =>
                reg_data_out <= reg_load_label;
            when "101" =>
                reg_data_out <= reg_query_feat;
            when "110" =>
                reg_data_out <= (31 downto 21 => '0') & core_idx1 & core_l3 & core_l2 & core_l1 & core_pred;
            when "111" =>
                reg_data_out <= core_d3(9 downto 0) & core_d2 & core_d1;
            when others =>
                reg_data_out <= (others => '0');
        end case;
    end process;

    process (S_AXI_ACLK)
    begin
        if rising_edge(S_AXI_ACLK) then
            if S_AXI_ARESETN = '0' then
                axi_rdata <= (others => '0');
            else
                if slv_reg_rden = '1' then
                    axi_rdata <= reg_data_out;
                end if;
            end if;
        end if;
    end process;

    u_knn_core : knn_core
        generic map (
            MAX_SAMPLES => MAX_SAMPLES
        )
        port map (
            clk            => S_AXI_ACLK,
            resetn         => S_AXI_ARESETN,
            wr_sample_en   => wr_sample_en,
            load_idx       => reg_load_idx(4 downto 0),
            load_feat      => reg_load_feat,
            load_label     => reg_load_label(3 downto 0),
            start_pulse    => start_pulse,
            k_mode         => reg_ctrl(1),
            num_samples    => reg_ctrl(13 downto 8),
            query_feat     => reg_query_feat,
            busy           => core_busy,
            done           => core_done,
            fsm_state_out  => core_fsm,
            latency_cycles => core_latency,
            pred_class     => core_pred,
            top1_label     => core_l1,
            top2_label     => core_l2,
            top3_label     => core_l3,
            nearest_idx    => core_idx1,
            min_dist1      => core_d1,
            min_dist2      => core_d2,
            min_dist3      => core_d3
        );

end architecture arch_imp;
