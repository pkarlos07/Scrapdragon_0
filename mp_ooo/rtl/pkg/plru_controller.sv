// controller to manage plru logic
module plru_controller
(
    input   logic           clk,
    input   logic           rst,
    input   logic           update_plru,

    input   logic   [3:0]   set,

    input   logic   [1:0]   plru_input_way,
    output  logic   [1:0]   plru_evict_way
);

    logic           plru_web;
    logic   [2:0]   plru_din;
    logic   [2:0]   plru_data;

    assign plru_web = !update_plru;

    sp_ff_array #(
        .WIDTH      (3)
    ) lru_array (
        .clk0       (clk),
        .rst0       (rst),
        .csb0       ('0),
        .web0       (plru_web),
        .addr0      (set),
        .din0       (plru_din),
        .dout0      (plru_data)
    );

    // find block to evict
    always_comb begin
        // 01|23 (bit 0)
        plru_evict_way[1] = !plru_data[0];
        // 0|1 || 2|3
        plru_evict_way[0] = (plru_data[0]) ? !plru_data[1] : !plru_data[2];

        // update plru array
        plru_din[0] = plru_input_way[1];
        plru_din[1] = (plru_input_way[1]) ? plru_data[1] : plru_input_way[0];
        plru_din[2] = (plru_input_way[1]) ? plru_input_way[0] : plru_data[2];
    end

endmodule : plru_controller