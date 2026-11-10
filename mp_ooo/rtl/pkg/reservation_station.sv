module reservation_station // this is a modified FIFO
import rv32im_types::*;
#(
    parameter DEPTH = 8, // ASSUMES POWER OF 2 DEPTH
    parameter DEPTH_LOG2 = $clog2(DEPTH),
    parameter BROADCAST_WIDTH = 4
)
(
    input   logic               clk,
    input   logic               rst,

    input   stage_reg_t         data_i,
    output  stage_reg_t         data_o,

    input   logic               push,   // adds to the queue
    input   logic               pop,    // pops from the queue

    output  logic               full,   // writes do nothing unless a read is concurrent
    output  logic               empty,  // reads do nothing unless a write is concurrent

    input   logic   [31:0]              forwarding_broadcast_data   [BROADCAST_WIDTH],
    input   logic   [(PRF_BITS-1):0]    forwarding_broadcast_addr   [BROADCAST_WIDTH],
    input   logic   [(BROADCAST_WIDTH-1):0] forwarding_broadcast_valid
);
    stage_reg_t queue   [DEPTH];
    stage_reg_t data_i_forwarded;
    stage_reg_t head_forwarded;

    logic   [DEPTH_LOG2-1:0]    next_wr;
    logic   [DEPTH_LOG2-1:0]    next_re;

    logic [DEPTH_LOG2-1:0] next_wr_push;
    logic [DEPTH_LOG2-1:0] next_re_pop;
    assign next_wr_push = (next_wr == DEPTH_LOG2'(DEPTH - 1'd1)) ? '0 : DEPTH_LOG2'(next_wr + 1'd1);
    assign next_re_pop = (next_re == DEPTH_LOG2'(DEPTH - 1'd1)) ? '0 : DEPTH_LOG2'(next_re + 1'd1);

    logic   [DEPTH_LOG2-1:0]    first_valid_instr;

    always_ff @(posedge clk) begin
        if (rst) begin
            next_wr         <= '0;
            next_re         <= '0;
            //data_o          <= '0;
            for (integer i = 0; i < DEPTH; i++) begin
                queue[i]    <= '0;
            end
        end else begin
            if (push && pop) begin // if we are reading and writing (always valid)
                queue[first_valid_instr]    <= queue[next_re]; // swap first valid and first
                queue[next_re]              <= '0; // zero out on deallocation to help combinational logic below
                queue[next_wr]              <= data_i;
                next_wr                     <= next_wr_push;
                next_re                     <= next_re_pop;
            end else if (pop && !empty) begin // if this is a valid read
                queue[first_valid_instr]    <= queue[next_re]; // swap first valid and first
                queue[next_re]              <= '0; // zero out on deallocation to help combinational logic below
                next_re                     <= next_re_pop;
            end else if (push && !full) begin // if this is a valid write
                queue[next_wr]              <= data_i;
                next_wr                     <= next_wr_push;
            end


            // now we do the broadcast checking - this is why this is a separate module from regular FIFOs
            for (integer j=0; j<DEPTH; j++) begin
                for (integer i=0; i<BROADCAST_WIDTH; i++) begin // rs hazard checking
                    if (queue[j].valid
                            && !queue[j].rs1_valid
                            && (queue[j].rs1_paddr == forwarding_broadcast_addr[i])) begin
                        queue[j].rs1_v      <= forwarding_broadcast_data[i];
                        queue[j].rs1_valid  <= 1'b1;
                    end
                    if (queue[j].valid
                            && !queue[j].rs2_valid
                            && (queue[j].rs2_paddr == forwarding_broadcast_addr[i])) begin
                        queue[j].rs2_v      <= forwarding_broadcast_data[i];
                        queue[j].rs2_valid  <= 1'b1;
                    end
                end
            end
            if (push && pop) begin // if we are reading and writing (always valid)
                queue[first_valid_instr] <= head_forwarded; // swap first valid and first
                queue[next_re] <= '0; // zero out on deallocation to help combinational logic below
                queue[next_wr]  <= data_i_forwarded;
                next_wr         <= next_wr_push;
                next_re         <= next_re_pop;
            end else if (pop && !empty) begin // if this is a valid read
                queue[first_valid_instr] <= head_forwarded; // swap first valid and first
                queue[next_re] <= '0; // zero out on deallocation to help combinational logic below
                next_re         <= next_re_pop;
            end else if (push && !full) begin // if this is a valid write
                queue[next_wr]  <= data_i_forwarded;
                next_wr         <= next_wr_push;
            end
        end
    end

    // COMBINATIONALLY OUTPUT THE FIRST VALID INSTRUCTION
    //      then we can swap its entry in the queue with the front when we pop
    always_comb begin
        data_o = '0;
        first_valid_instr = next_re;
        for (integer unsigned j = 0; j < DEPTH; j++) begin
            // assumes power of 2 depth for proper overflow
            if (queue[DEPTH_LOG2'(next_re + j)].valid && 
                    queue[DEPTH_LOG2'(next_re + j)].rs1_valid && 
                    queue[DEPTH_LOG2'(next_re + j)].rs2_valid) begin
                data_o              = queue[DEPTH_LOG2'(next_re + j)];
                first_valid_instr   = DEPTH_LOG2'(next_re + j);
                break;
            end
        end
    end

    // save previous state of input in case of forwarding issues
    always_comb begin
        data_i_forwarded = data_i;
        for (integer i = 0; i < BROADCAST_WIDTH; i++) begin
            if (forwarding_broadcast_valid[i] && data_i.valid) begin
                if (!data_i.rs1_valid &&
                    data_i.rs1_paddr == forwarding_broadcast_addr[i]) begin
                    data_i_forwarded.rs1_v = forwarding_broadcast_data[i];
                    data_i_forwarded.rs1_valid = 1'b1;
                end

                if (!data_i.rs2_valid &&
                    data_i.rs2_paddr == forwarding_broadcast_addr[i]) begin
                    data_i_forwarded.rs2_v = forwarding_broadcast_data[i];
                    data_i_forwarded.rs2_valid = 1'b1;
                end
            end
        end
    end

    // save previous state of head for forwarding
    always_comb begin
        head_forwarded = queue[next_re];
        for (integer i = 0; i < BROADCAST_WIDTH; i++) begin
            if (forwarding_broadcast_valid[i] && queue[next_re].valid) begin
                if (!queue[next_re].rs1_valid &&
                    queue[next_re].rs1_paddr == forwarding_broadcast_addr[i]) begin
                    head_forwarded.rs1_v = forwarding_broadcast_data[i];
                    head_forwarded.rs1_valid = 1'b1;
                end

                if (!queue[next_re].rs2_valid &&
                    queue[next_re].rs2_paddr == forwarding_broadcast_addr[i]) begin
                    head_forwarded.rs2_v = forwarding_broadcast_data[i];
                    head_forwarded.rs2_valid = 1'b1;
                end
            end
        end
    end

    assign full = (next_wr_push == next_re);
    assign empty = (next_re == next_wr);

endmodule : reservation_station