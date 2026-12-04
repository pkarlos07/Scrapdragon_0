module prf
import rv32im_types::*;
#(
    parameter SIZE = PRF_SIZE,
    parameter BITS = PRF_BITS,
    parameter WPORTS = 4,
    parameter COMMIT_WIDTH = 4,
    parameter NUM_WAYS = 2
)
(
    input   logic                   clk,
    input   logic                   rst,
    input   logic                   flush,

    // read ports
    input   logic   [(BITS-1):0]    rs1_s           [NUM_WAYS],
    input   logic   [(BITS-1):0]    rs2_s           [NUM_WAYS],
    output  logic   [31:0]          rs1_v           [NUM_WAYS],
    output  logic   [31:0]          rs2_v           [NUM_WAYS],
    output  logic                   prf_rs1_valid   [NUM_WAYS], 
    output  logic                   prf_rs2_valid   [NUM_WAYS],

    // write ports
    input   logic                   prf_wmask       [WPORTS],
    input   logic   [(BITS-1):0]    rd_s            [WPORTS],
    input   logic   [31:0]          rd_v            [WPORTS],
    
    // alloc/dealloc ports
    input   logic                   alloc           [NUM_WAYS],
    output  logic   [(BITS-1):0]    new_paddr       [NUM_WAYS],
    input   logic                   dealloc         [COMMIT_WIDTH],
    input   logic   [(BITS-1):0]    old_paddr       [COMMIT_WIDTH],
    input   logic   [(BITS-1):0]    aaddr_validate  [COMMIT_WIDTH],     // sent from commit, sends this when it validates an instruction
    output  space_t                 prf_space
);

    prf_entry               data        [SIZE];
    logic   [31:0]          rs1         [NUM_WAYS];
    logic   [31:0]          rs2         [NUM_WAYS];

    logic   [(SIZE-1):0]    used_bitmap;
    logic   [(SIZE-1):0]    aaddr_bitmap; 
    // bitmap of addresses that are currently 'valid' i.e. rd_v has been committed (in case of flush, used_bitmap becomes aaddr_bitmap)
    //      an aaddr is marked 'valid' if aaddr_validate is asserted on a commit, and it remains that way until deallocated
    logic                   empty;

    // write logic
    always_ff @(posedge clk) begin
        if (rst) begin
            for (integer i = 0; i < SIZE; i++) begin
                data[i]                 <= '0;
            end
        end else begin
            for (integer unsigned w = 0; w < NUM_WAYS; w++) begin
                if (alloc[w] && (prf_space > 2'(w)) && new_paddr[w] != '0) begin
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
    end

    // allocation assignment logic
    always_comb begin
        for (integer unsigned w = 0; w < NUM_WAYS; w++) begin
            new_paddr[w]                = '0;
            if (alloc[w] && (prf_space > 2'(w))) begin
                for (integer unsigned i = 0; i < SIZE; i++) begin
                    if (used_bitmap[i] == '0) begin
                        new_paddr[w]    = BITS'(i);
                    end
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

            if (alloc[0] && (prf_space != full)) begin
                used_bitmap[new_paddr[0]]  <= '1;
            end else if (alloc[1] && (prf_space != one_left)) begin
                used_bitmap[new_paddr[1]]  <= '1;
            end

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
        for (integer unsigned w = 0; w < NUM_WAYS; w++) begin
            rs1[w] = data[rs1_s[w]].value;
            rs2[w] = data[rs2_s[w]].value;
            prf_rs1_valid[w] = (rs1_s[w] == '0) ? 1'b1 : data[rs1_s[w]].valid;
            prf_rs2_valid[w] = (rs2_s[w] == '0) ? 1'b1 : data[rs2_s[w]].valid;
            for (integer i = 0; i < WPORTS; i++) begin
                if (prf_wmask[i] && rd_s[i] != '0) begin
                    if (rd_s[i] == rs1_s[w]) begin
                        rs1[w]              = rd_v[i];
                        prf_rs1_valid[w]    = 1'b1;
                    end
                    if (rd_s[i] == rs2_s[w]) begin
                        rs2[w]              = rd_v[i];
                        prf_rs2_valid[w]    = 1'b1;
                    end
                end
            end
            if (rst) begin
                rs1_v[w]    = 'x;
                rs2_v[w]    = 'x;
            end else begin
                rs1_v[w]    = (rs1_s[w] != '0) ? rs1[w] : '0;
                rs2_v[w]    = (rs2_s[w] != '0) ? rs2[w] : '0;
            end
        end
    end

    assign empty    = (used_bitmap == '0);
    always_comb begin
        // count free spots to determine space
        unique case (~used_bitmap)
            32'd0:      prf_space = full;
            32'd1:      prf_space = one_left;
            32'd2:      prf_space = two_or_more;
            default:    prf_space = two_or_more;
        endcase
    end

endmodule : prf