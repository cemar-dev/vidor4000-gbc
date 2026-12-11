
module gbc_joypad (
    input wire [1:0] select_bits,

    input wire btn_right,
    input wire btn_left,
    input wire btn_up,
    input wire btn_down,

    input wire btn_a,
    input wire btn_b,
    input wire btn_select,
    input wire btn_start,

    output wire [7:0] joyp_data
);

    // Ingressi attivi alti:
    // 1 = premuto, 0 = rilasciato.

    wire [3:0] directions = {
        ~btn_down,
        ~btn_up,
        ~btn_left,
        ~btn_right
    };

    wire [3:0] buttons = {
        ~btn_start,
        ~btn_select,
        ~btn_b,
        ~btn_a
    };

    // select_bits[0] = selezione direzioni (bit 4)
    // select_bits[1] = selezione pulsanti (bit 5)

    wire [3:0] low_nibble =
        (select_bits[0] == 1'b0 ? directions : 4'b1111) &
        (select_bits[1] == 1'b0 ? buttons : 4'b1111);

    assign joyp_data = {
        2'b11,
        select_bits,
        low_nibble
    };

endmodule
