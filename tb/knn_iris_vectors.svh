localparam int IRIS_N_PROTO = 32;
bit [31:0] iris_proto_feat [0:31] = '{
    32'hA4917FCA,
    32'h988143AE,
    32'h8D9134CA,
    32'h8D8BF9A5,
    32'h8D8643B7,
    32'h8186079C,
    32'h8D8634AE,
    32'h9881F993,
    32'h8D8B70AE,
    32'h8D811681,
    32'h8D8125A5,
    32'h172C165B,
    32'h2312F9F7,
    32'h2322F9DC,
    32'h23228112,
    32'h453116F7,
    32'h0C17EA24,
    32'h2322EA00,
    32'hF4FD9FD3,
    32'h2322F9CA,
    32'h0C1D901B,
    32'hF4D4AEAE,
    32'h3A22AE9C,
    32'h457FEA76,
    32'h4565AE40,
    32'h7F4B1624,
    32'h2E65F96D,
    32'h5175DB7F,
    32'h735BDB24,
    32'h5141CCEE,
    32'h7F6A1649,
    32'h513CAE1B
};
bit [3:0] iris_proto_label [0:31] = '{
    4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd1, 4'd1, 4'd1, 4'd1, 4'd1, 4'd1, 4'd1, 4'd1, 4'd1, 4'd1, 4'd1, 4'd2, 4'd2, 4'd2, 4'd2, 4'd2, 4'd2, 4'd2, 4'd2, 4'd2, 4'd2
};
bit [31:0] iris_test_feat [0:5] = '{
    32'h8D8143AE, 32'h8D8B3493, 32'hE9E39F9C, 32'h0C08DB09, 32'h5C41162D, 32'h175BBD09
};
bit [3:0] iris_test_exp_k1 [0:5] = '{4'd0, 4'd0, 4'd1, 4'd1, 4'd2, 4'd2};
bit [3:0] iris_test_exp_k3 [0:5] = '{4'd0, 4'd0, 4'd1, 4'd1, 4'd2, 4'd2};
bit [10:0] iris_test_exp_d1 [0:5] = '{11'd11, 11'd32, 11'd59, 11'd57, 11'd54, 11'd122};
