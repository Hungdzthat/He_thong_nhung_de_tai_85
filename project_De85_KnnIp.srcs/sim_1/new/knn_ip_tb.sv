`timescale 1ns / 1ps
import axi_vip_pkg::*;
import design_1_axi_vip_0_0_pkg::*;

module knn_vip_sim();

    bit aclk = 0;
    bit aresetn = 0;

    localparam xil_axi_ulong BASE_ADDR      = 32'h44A00000;
    localparam xil_axi_ulong REG_CTRL       = BASE_ADDR + 32'h00;
    localparam xil_axi_ulong REG_STATUS     = BASE_ADDR + 32'h04;
    localparam xil_axi_ulong REG_LOAD_IDX   = BASE_ADDR + 32'h08;
    localparam xil_axi_ulong REG_LOAD_FEAT  = BASE_ADDR + 32'h0C;
    localparam xil_axi_ulong REG_LOAD_LABEL = BASE_ADDR + 32'h10;
    localparam xil_axi_ulong REG_QUERY_FEAT = BASE_ADDR + 32'h14;
    localparam xil_axi_ulong REG_RESULT     = BASE_ADDR + 32'h18;
    localparam xil_axi_ulong REG_MIN_DIST   = BASE_ADDR + 32'h1C;

    xil_axi_prot_t prot = 0;
    xil_axi_resp_t resp;

    `include "knn_iris_vectors.svh"

    always #5ns aclk = ~aclk;

    design_1_wrapper DUT (
        .aclk_0    (aclk),
        .aresetn_0 (aresetn)
    );

    design_1_axi_vip_0_0_mst_t master_agent;

    int pass_cnt = 0;
    int fail_cnt = 0;
    int fd;

    function automatic bit [31:0] pack4(input byte signed f0, input byte signed f1, input byte signed f2, input byte signed f3);
        return {f3, f2, f1, f0};
    endfunction

    task automatic write_reg(input xil_axi_ulong addr, input bit [31:0] val);
        master_agent.AXI4LITE_WRITE_BURST(addr, prot, val, resp);
        if (resp != XIL_AXI_RESP_OKAY) begin
            $display("[FAIL] AXI Write resp=%0d at 0x%08X", resp, addr);
            fail_cnt++;
        end
    endtask

    task automatic read_reg(input xil_axi_ulong addr, output bit [31:0] val);
        master_agent.AXI4LITE_READ_BURST(addr, prot, val, resp);
        if (resp != XIL_AXI_RESP_OKAY) begin
            $display("[FAIL] AXI Read resp=%0d at 0x%08X", resp, addr);
            fail_cnt++;
        end
    endtask

    task automatic load_sample(input int idx, input bit [31:0] feat, input bit [3:0] lbl);
        write_reg(REG_LOAD_IDX,   idx[31:0]);
        write_reg(REG_LOAD_FEAT,  feat);
        write_reg(REG_LOAD_LABEL, {28'd0, lbl});
        write_reg(REG_CTRL,       32'h00002004);
    endtask

    task automatic run_infer(
        input  bit [31:0] q_feat,
        input  bit        k_mode,
        input  int        n_samp,
        output bit [3:0]  pred,
        output bit [3:0]  l1,
        output bit [3:0]  l2,
        output bit [3:0]  l3,
        output bit [4:0]  idx1,
        output bit [10:0] d1,
        output bit [10:0] d2,
        output bit [7:0]  lat_cyc
    );
        bit [31:0] st, res, md, ctrl;
        int guard;
        write_reg(REG_QUERY_FEAT, q_feat);
        ctrl = ({26'd0, n_samp[5:0]} << 8) | (k_mode ? 32'h00000003 : 32'h00000001);
        write_reg(REG_CTRL, ctrl);
        guard = 0;
        do begin
            read_reg(REG_STATUS, st);
            guard++;
        end while ((st[1] == 1'b0) && (guard < 200));
        if (st[1] == 1'b0) begin
            $display("[FAIL] Timeout waiting for DONE!");
            fail_cnt++;
        end
        lat_cyc = st[15:8];
        read_reg(REG_RESULT, res);
        read_reg(REG_MIN_DIST, md);
        pred = res[3:0];
        l1   = res[7:4];
        l2   = res[11:8];
        l3   = res[15:12];
        idx1 = res[20:16];
        d1   = md[10:0];
        d2   = md[21:11];
    endtask

    task automatic check_case(
        input string     name,
        input bit [3:0]  got_pred, input bit [3:0] exp_pred,
        input bit [10:0] got_d1,   input bit [10:0] exp_d1,
        input bit [7:0]  got_lat,  input bit [7:0] exp_lat
    );
        if ((got_pred === exp_pred) && (got_d1 === exp_d1) && (got_lat === exp_lat)) begin
            $display("[PASS] %s | pred=%0d (exp %0d) | d1=%0d (exp %0d) | lat=%0d cyc @ %0t",
                     name, got_pred, exp_pred, got_d1, exp_d1, got_lat, $time);
            $fwrite(fd, "%s,PASS,%0d,%0d,%0d,%0d,%0d\n", name, got_pred, exp_pred, got_d1, exp_d1, got_lat);
            pass_cnt++;
        end else begin
            $display("[FAIL] %s | pred=%0d (exp %0d) | d1=%0d (exp %0d) | lat=%0d (exp %0d) @ %0t",
                     name, got_pred, exp_pred, got_d1, exp_d1, got_lat, exp_lat, $time);
            $fwrite(fd, "%s,FAIL,%0d,%0d,%0d,%0d,%0d\n", name, got_pred, exp_pred, got_d1, exp_d1, got_lat);
            fail_cnt++;
        end
    endtask

    initial begin
        bit [31:0] rd;
        bit [3:0]  pred, l1, l2, l3;
        bit [4:0]  idx1;
        bit [10:0] d1, d2;
        bit [7:0]  lat_cyc;
        int i;

        fd = $fopen("xsim_vip_results.csv", "w");
        $fwrite(fd, "test_case,status,got_pred,exp_pred,got_d1,exp_d1,latency_cycles\n");

        master_agent = new("master vip agent", DUT.design_1_i.axi_vip_0.inst.IF);
        master_agent.set_agent_tag("Master VIP");
        master_agent.set_verbosity(0);
        master_agent.start_master();

        #200ns;
        aresetn = 1;
        #40ns;

        $display("======================================================================");
        $display("  XSIM AXI VIP VERIFICATION - DE 85 knn_ip v1.0 (100 MHz)");
        $display("======================================================================");

        write_reg(REG_QUERY_FEAT, 32'h1234ABCD);
        read_reg(REG_QUERY_FEAT, rd);
        if (rd === 32'h1234ABCD) begin
            $display("[PASS] Case1_RegRW | QUERY_FEAT readback = 0x%08X", rd);
            $fwrite(fd, "Case1_RegRW,PASS,0,0,0,0,0\n");
            pass_cnt++;
        end else begin
            $display("[FAIL] Case1_RegRW | got 0x%08X exp 0x1234ABCD", rd);
            $fwrite(fd, "Case1_RegRW,FAIL,0,0,0,0,0\n");
            fail_cnt++;
        end

        for (i = 0; i < 32; i++) begin
            load_sample(i, pack4(8'sd100, 8'sd100, 8'sd100, 8'sd100), 4'd0);
        end

        load_sample(0, pack4(8'sd1, 8'sd0, 8'sd0, 8'sd0), 4'd0);
        load_sample(1, pack4(8'sd2, 8'sd0, 8'sd0, 8'sd0), 4'd1);
        load_sample(2, pack4(8'sd3, 8'sd0, 8'sd0, 8'sd0), 4'd1);

        load_sample(10, pack4(-8'sd50, -8'sd50, -8'sd50, -8'sd50), 4'd2);
        load_sample(11, pack4(-8'sd49, -8'sd50, -8'sd50, -8'sd50), 4'd2);
        load_sample(12, pack4(-8'sd48, -8'sd50, -8'sd50, -8'sd50), 4'd2);

        load_sample(20, pack4(8'sd51, 8'sd0, 8'sd0, 8'sd0), 4'd2);
        load_sample(21, pack4(8'sd52, 8'sd0, 8'sd0, 8'sd0), 4'd0);
        load_sample(22, pack4(8'sd53, 8'sd0, 8'sd0, 8'sd0), 4'd1);

        load_sample(31, pack4(-8'sd128, -8'sd128, -8'sd128, -8'sd128), 4'd2);

        run_infer(pack4(8'sd0, 8'sd0, 8'sd0, 8'sd0), 1'b0, 32, pred, l1, l2, l3, idx1, d1, d2, lat_cyc);
        check_case("Case2_k1_Nearest", pred, 4'd0, d1, 11'd1, lat_cyc, 8'd35);

        run_infer(pack4(-8'sd50, -8'sd50, -8'sd50, -8'sd50), 1'b1, 32, pred, l1, l2, l3, idx1, d1, d2, lat_cyc);
        check_case("Case3_k3_Unanimous_3of3", pred, 4'd2, d1, 11'd0, lat_cyc, 8'd35);

        run_infer(pack4(8'sd0, 8'sd0, 8'sd0, 8'sd0), 1'b1, 32, pred, l1, l2, l3, idx1, d1, d2, lat_cyc);
        check_case("Case4_k3_Majority_2of3", pred, 4'd1, d1, 11'd1, lat_cyc, 8'd35);

        run_infer(pack4(8'sd50, 8'sd0, 8'sd0, 8'sd0), 1'b1, 32, pred, l1, l2, l3, idx1, d1, d2, lat_cyc);
        check_case("Case5_k3_TieBreak_111", pred, 4'd2, d1, 11'd1, lat_cyc, 8'd35);

        run_infer(pack4(-8'sd128, -8'sd128, -8'sd128, -8'sd128), 1'b0, 32, pred, l1, l2, l3, idx1, d1, d2, lat_cyc);
        check_case("Case6A_Int8_MinBound_d0", pred, 4'd2, d1, 11'd0, lat_cyc, 8'd35);

        load_sample(0, pack4(-8'sd128, -8'sd128, -8'sd128, -8'sd128), 4'd1);
        run_infer(pack4(8'sd127, 8'sd127, 8'sd127, 8'sd127), 1'b0, 1, pred, l1, l2, l3, idx1, d1, d2, lat_cyc);
        check_case("Case6B_Int8_MaxDist_1020", pred, 4'd1, d1, 11'd1020, lat_cyc, 8'd4);

        for (i = 0; i < 32; i++) begin
            load_sample(i, iris_proto_feat[i], iris_proto_label[i]);
        end
        for (i = 0; i < 6; i++) begin
            run_infer(iris_test_feat[i], 1'b0, 32, pred, l1, l2, l3, idx1, d1, d2, lat_cyc);
            check_case($sformatf("Iris_Real_%0d_k1", i), pred, iris_test_exp_k1[i], d1, iris_test_exp_d1[i], lat_cyc, 8'd35);

            run_infer(iris_test_feat[i], 1'b1, 32, pred, l1, l2, l3, idx1, d1, d2, lat_cyc);
            check_case($sformatf("Iris_Real_%0d_k3", i), pred, iris_test_exp_k3[i], d1, iris_test_exp_d1[i], lat_cyc, 8'd35);
        end

        $fclose(fd);
        $display("======================================================================");
        $display("  SUMMARY: PASS = %0d | FAIL = %0d", pass_cnt, fail_cnt);
        if (fail_cnt == 0)
            $display("  ALL TESTS PASSED");
        else
            $display("  SOME TESTS FAILED");
        $display("======================================================================");
        #50ns;
        $finish;
    end

endmodule
