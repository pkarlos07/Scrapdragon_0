module prf
#(
    parameter SIZE = 64,
    parameter IDX_WIDTH = $clog2(SIZE)
)
(
    input   logic           clk,
    input   logic           rst,
    input   logic           regf_we,
    input   logic           alloc,
    input   logic           dealloc,

    input   logic   [31:0]  rd_v,
    input   logic   [(IDX_WIDTH-1):0]   rs1_s, rs2_s, rd_s,

    output  logic   [(IDX_WIDTH-1):0]   p_addr,
    output  logic   [31:0]  rs1_v, rs2_v
);

    prf_entry                   data [SIZE];
    logic   [31:0]              rs1, rs2;

    logic   [(IDX_WIDTH-1):0]   head_ptr, tail_ptr;
    logic                       full, empty;

    always_ff @(posedge clk) begin
        if (rst) begin
            for (integer i = 0; i < 32; i++) begin
                data[i] <= (prf_entry)'0;
            end
        end else if (regf_we && (rd_s != IDX_WIDTH'd0)) begin
            data[rd_s].value    <= rd_v;
            data[rd_s].valid    <= '1;
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            head_ptr    <= '0;
            tail_ptr    <= '0;
        end else begin
            if (alloc && !full) begin
                p_addr          <= tail_ptr;
                tail_ptr        <= (tail_ptr + '1) % SIZE;
            end
            if (dealloc && !empty) begin
                head_ptr        <= (head_ptr + '1) % SIZE;
            end
        end
    end

    always_comb begin
        if (rst) begin
            rs1_v = 'x;
            rs2_v = 'x;
        end else begin
            rs1_v = (rs1_s != IDX_WIDTH'd0) ? rs1 : '0;
            rs2_v = (rs2_s != IDX_WIDTH'd0) ? rs2 : '0;
        end
    end

    assign rs1 = (regf_we && rd_s == rs1_s)
            ? rd_v : data[rs1_s];

    assign rs2 = (regf_we && rd_s == rs2_s)
            ? rd_v : data[rs2_s];

    assign empty    = (!rst && (tail_ptr == head_ptr));
    assign full     = (!rst && (tail_ptr + '1 == head_ptr));

endmodule : prf