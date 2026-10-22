// Tip: consider copying  mp_verif/rtl/cpu/types.sv over here
package rv32im_types;

endpackage

typedef enum logic [1:0] {
    IDLE        = 2'b00,
    HIT         = 2'b01,
    WRITEBACK   = 2'b10,
    ALLOCATE    = 2'b11
} cache_state;