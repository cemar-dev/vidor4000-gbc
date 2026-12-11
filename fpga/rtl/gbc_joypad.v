
module gbc_joypad (
    input  wire [1:0] select_bits,

    // Direzioni DualShock 4
    input  wire btn_right,
    input  wire btn_left,
    input  wire btn_up,
    input  wire btn_down,

    // Pulsanti DualShock 4
    input  wire btn_a,
    input  wire btn_b,
    input  wire btn_select,
    input  wire btn_start,

    // Registro JOYP letto dalla CPU
    output wire [7:0] joyp_data
);

    // Tutti i pulsanti sono attivi alti in ingresso:
    // 1 = premuto, 0 = rilasciato.

    // Gruppo direzioni: P14, bit 4 = 0
    wire [3:0] directions = {
        ~btn_down,
        ~btn_up,
        ~btn_left,
        ~btn_right
    };

    // Gruppo pulsanti: P15, bit 5 = 0
    wire [3:0] buttons = {
        ~btn_start,
        ~btn_select,
        ~btn_b,
        ~btn_a
    };

    // I bit selezionati vengono combinati con AND,
    // come nel comportamento del Game Boy Color.
    wire [3:0] low_nibble =
        (select_bits[4-4] == 1'b0 ? directions : 4'b1111) &
        (select_bits[5-4] == 1'b0 ? buttons    : 4'b1111);

    assign joyp_data = {
        2'b11,
        select_bits,
        low_nibble
    };

endmodule
