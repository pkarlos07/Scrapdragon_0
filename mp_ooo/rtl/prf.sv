module prf
import rv32im_types::*;
#(
    parameter SIZE = 64,
    parameter BITS = $clog2(SIZE)
    parameter WPORTS = 4,
)
(
    input   logic           clk,
    input   logic           rst,

    // read ports
    input   logic   [(BITS-1):0]    rs1_s, rs2_s,
    output  logic   [31:0]          rs1_v, rs2_v,

    // write ports
    input   logic   [(WPORTS-1):0]  prf_wmask,
    input   logic   [31:0]          rd_v    [WPORTS],
    input   logic   [(BITS-1):0]    rd_s    [WPORTS],
    
    // alloc/dealloc ports
    input   logic                   alloc,
    output  logic   [(BITS-1):0]    new_paddr,
    input   logic                   dealloc,
    input   logic   [(BITS-1):0]    old_paddr,
);

    prf_entry               data [SIZE];
    logic   [31:0]          rs1, rs2;

    logic   [(SIZE-1):0]    used_bitmap;
    logic                   full, empty;

    // write logic
    always_ff @(posedge clk) begin
        if (rst) begin
            for (integer i = 0; i < 32; i++) begin
                data[i] <= (prf_entry)'0;
            end
        end else begin
            for (integer i = 0; i < WPORTS; i++) begin
                if (prf_wmask[i] && rd_s[i] != 5'd0) begin
                    data[rd_s[i]].value    <= rd_v[i];
                    data[rd_s[i]].valid    <= '1;
                end
            end
        end
    end

    // allocation assignment logic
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

    // update allocation table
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

    // read logic
    always_comb begin
        if (rst) begin
            rs1_v = 'x;
            rs2_v = 'x;
        end else begin
            rs1_v = (rs1_s != BITS'd0) ? rs1 : '0;
            rs2_v = (rs2_s != BITS'd0) ? rs2 : '0;
        end
    end

    // TODO: NEEDS UPDATING
    // logic for reading while writing
    // assign rs1 = (prf_we && rd_s == rs1_s)
    //         ? rd_v : data[rs1_s];
    //
    // assign rs2 = (prf_we && rd_s == rs2_s)
    //         ? rd_v : data[rs2_s];
    
    assign rs1 = data[rs1_s];
    assign rs2 = data[rs2_s];

    assign empty    = (used_bitmap == '0);
    assign full     = (used_bitmap == '1);

endmodule : prf