module prf
import rv32im_types::*;
#(
    parameter SIZE = PRF_SIZE,
    parameter BITS = PRF_BITS,
    parameter WPORTS = 4,
    parameter COMMIT_WIDTH = 4,
    parameter LOAD_PORT = WPORTS-1
)
(
    input   logic                   clk,
    input   logic                   rst,
    input   logic                   flush,

    // read ports
    input   logic   [(BITS-1):0]    rs1_s, rs2_s,
    output  logic   [31:0]          rs1_v, rs2_v,
    output  logic                   prf_rs1_valid, prf_rs2_valid,

    // write ports
    input   logic   [(WPORTS-1):0]  prf_wmask,
    input   logic   [(BITS-1):0]    rd_s        [WPORTS],
    input   logic   [31:0]          rd_v        [WPORTS],
    
    // alloc/dealloc ports
    input   logic                   alloc,
    output  logic   [(BITS-1):0]    new_paddr,
    input   logic                   dealloc         [COMMIT_WIDTH],
    input   logic   [(BITS-1):0]    old_paddr       [COMMIT_WIDTH],
    input   logic   [(BITS-1):0]    aaddr_validate  [COMMIT_WIDTH],     // sent from commit, sends this when it validates an instruction
    output  logic                   prf_full
);

    prf_entry               data        [SIZE];
    logic   [31:0]          rs1, rs2;

    logic   [(SIZE-1):0]    used_bitmap;
    logic   [(SIZE-1):0]    aaddr_bitmap; 
    // bitmap of addresses that are currently 'valid' i.e. rd_v has been committed (in case of flush, used_bitmap becomes aaddr_bitmap)
    //      an aaddr is marked 'valid' if aaddr_validate is asserted on a commit, and it remains that way until deallocated
    logic                   full, empty;
    assign prf_full = full;

    // write logic
    always_ff @(posedge clk) begin
        if (rst) begin
            for (integer i = 0; i < SIZE; i++) begin
                data[i]                 <= '0;
            end
        end else begin
            if (alloc && !full && new_paddr != '0) begin
                data[new_paddr].valid   <= '0;
            end
            for (integer i = 0; i < WPORTS; i++) begin
                if (prf_wmask[i] && rd_s[i] != '0) begin
                    data[rd_s[i]].value <= rd_v[i];
                    data[rd_s[i]].valid <= '1;
                end
            end
        end
    end

    // allocation assignment logic
    always_comb begin
        new_paddr               = '0;
        if (alloc && !full) begin
            for (integer unsigned i = 0; i < SIZE; i++) begin
                if (used_bitmap[i] == '0) begin
                    new_paddr   = BITS'(i);
                end
            end
        end
    end

    // update allocation table
    always_ff @(posedge clk) begin
        if (rst) begin
            used_bitmap                 <= '0;
            used_bitmap[0]              <= '1;
            aaddr_bitmap                <= '0;
            aaddr_bitmap[0]             <= '1;
        end else begin
            if (alloc && !full)
                used_bitmap[new_paddr]  <= '1;
            if (flush) begin
                used_bitmap <= aaddr_bitmap;
            end
            for (integer i = 0; i < COMMIT_WIDTH; i++) begin
                if (dealloc[i] && !empty) begin
                    if (old_paddr[i] != '0) begin // never invalidate x0
                        used_bitmap[old_paddr[i]]       <= '0;
                        aaddr_bitmap[old_paddr[i]]      <= '0;
                    end
                    aaddr_bitmap[aaddr_validate[i]]  <= 1'b1;
                    if (flush)
                        used_bitmap[aaddr_validate[i]] <= 1'b1; // if we commit and flush on the same cycle, make sure used_bitmap is accurate
                end
            end
        end
        // $display( "PRF: prf[61]=%h used_bitmap[61]=%b aaddr_bitmap[61]=%b aaddr_validate[0]=%d, empty=%b old_paddr[0]=%d",
        //     data[61].value,
        //     used_bitmap[61],
        //     aaddr_bitmap[61],
        //     aaddr_validate[0],
        //     empty,
        //     old_paddr[0]
        // );
    end

    // read logic
    // and logic for reading while writing
    always_comb begin
        rs1 = data[rs1_s].value;
        rs2 = data[rs2_s].value;
        prf_rs1_valid = (rs1_s == '0) ? 1'b1 : data[rs1_s].valid;
        prf_rs2_valid = (rs2_s == '0) ? 1'b1 : data[rs2_s].valid;
        for (integer i = 0; i < WPORTS; i++) begin
            if (prf_wmask[i] && rd_s[i] != '0) begin
                if (rd_s[i] == rs1_s) begin
                    rs1             = rd_v[i];
                    prf_rs1_valid   = 1'b1;
                end
                if (rd_s[i] == rs2_s) begin
                    rs2             = rd_v[i];
                    prf_rs2_valid   = 1'b1;
                end
            end
        end
        if (rst) begin
            rs1_v                   = 'x;
            rs2_v                   = 'x;
        end else begin
            rs1_v                   = (rs1_s != '0) ? rs1 : '0;
            rs2_v                   = (rs2_s != '0) ? rs2 : '0;
        end
    end

    assign empty    = (used_bitmap == '0);
    assign full     = (used_bitmap == '1);

endmodule : prf