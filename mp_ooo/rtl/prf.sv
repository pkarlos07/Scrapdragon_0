module prf
import rv32im_types::*;
#(
    parameter SIZE = 64,
    parameter BITS = $clog2(SIZE)
)
(
    input   logic           clk,
    input   logic           rst,
    input   logic           prf_we,
    input   logic           alloc,
    input   logic           dealloc,

    input   logic   [31:0]          rd_v,
    input   logic   [(BITS-1):0]    rs1_s, rs2_s, rd_s,
    input   logic   [(BITS-1):0]    old_paddr,

    output  logic   [(BITS-1):0]    new_paddr,
    output  logic   [31:0]          rs1_v, rs2_v
);

    prf_entry               data [SIZE];
    logic   [31:0]          rs1, rs2;

    logic   [(SIZE-1):0]    used_bitmap;
    logic                   full, empty;

    always_ff @(posedge clk) begin
        if (rst) begin
            for (integer i = 0; i < 32; i++) begin
                data[i] <= (prf_entry)'0;
            end
        end else if (prf_we && (rd_s != BITS'd0)) begin
            data[rd_s].value    <= rd_v;
            data[rd_s].valid    <= '1;
        end
    end

    always_comb begin
        new_paddr = '0;
        if (alloc && !full) begin
            for (unsigned integer i = 0; i < SIZE; i++) begin
                if (used_bitmap[i] == '0) begin
                    new_paddr = BITS'(i);
                end
            end
        end
    end

    always_ff @(posedge clk) begin
        if (rst)
            used_bitmap                 <= '0;
        else begin
            if (alloc && !full)
                used_bitmap[new_paddr]  <= '1;
            if (dealloc && !empty)
                used_bitmap[old_paddr]  <= '0;
        end
    end

    always_comb begin
        if (rst) begin
            rs1_v = 'x;
            rs2_v = 'x;
        end else begin
            rs1_v = (rs1_s != BITS'd0) ? rs1 : '0;
            rs2_v = (rs2_s != BITS'd0) ? rs2 : '0;
        end
    end

    assign rs1 = (prf_we && rd_s == rs1_s)
            ? rd_v : data[rs1_s];

    assign rs2 = (prf_we && rd_s == rs2_s)
            ? rd_v : data[rs2_s];

    assign empty    = (used_bitmap == '0);
    assign full     = (used_bitmap == '1);

endmodule : prf