module raaft
(
    input   logic           clk,
    input   logic           rst,
    input   logic           regf_we,
    input   logic   [31:0]  rd_v,
    input   logic   [4:0]   rs1_s, rs2_s, rd_s,

    output  logic   [31:0]  rs1_v, rs2_v
);

    raaft_entry     data    [32];
    logic   [31:0]  rs1, rs2;

    always_ff @(posedge clk) begin
        if (rst) begin
            for (integer i = 0; i < 32; i++) begin
                data[i] <= (raaft_entry)'0;
            end
        end else if (regf_we && (rd_s != 5'd0)) begin
            data[rd_s].value <= rd_v;
            data[]
        end
    end

    always_comb begin
        if (rst) begin
            rs1_v = 'x;
            rs2_v = 'x;
        end else begin
            rs1_v = (rs1_s != 5'd0) ? rs1 : '0;
            rs2_v = (rs2_s != 5'd0) ? rs2 : '0;
        end
    end

    assign rs1 = (regf_we && rd_s == rs1_s)
            ? rd_v : data[rs1_s];

    assign rs2 = (regf_we && rd_s == rs2_s)
            ? rd_v : data[rs2_s];



endmodule : raaft