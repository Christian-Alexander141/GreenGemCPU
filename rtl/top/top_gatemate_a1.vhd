-- GreenGemCPU - Top-Level fuer GateMate A1 (Ziel-FPGA der Schleifanlage)
-- Pinbelegung siehe constraints/gatemate_a1.pcf (an Board-Schema anpassen).
-- Gleiches SoC wie auf dem Arty S7-50, nur anderes Board-Top.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity top_gatemate_a1 is
    port (
        clk      : in  std_logic;                     -- 100 MHz Oszillator
        rst_n    : in  std_logic;                     -- Reset, aktiv low
        leds     : out std_logic_vector(7 downto 0);  -- Diagnose-LEDs
        uart_txd : out std_logic;                     -- USB-UART TX (FPGA -> PC)
        uart_rxd : in  std_logic;                     -- USB-UART RX (PC -> FPGA)
        gpio     : out std_logic_vector(31 downto 0);-- Schrittmotoren/Endschalter etc.
        gpio_in  : in  std_logic_vector(31 downto 0);
        pwm      : out std_logic                      -- Spindel-/Vorschub-PWM
    );
end entity top_gatemate_a1;

architecture rtl of top_gatemate_a1 is
    signal rst      : std_logic;
    signal gpio_out : std_logic_vector(31 downto 0);
    signal gpio_i   : std_logic_vector(31 downto 0);
begin

    rst <= not rst_n;

    leds     <= gpio_out(7 downto 0);
    gpio     <= gpio_out;
    gpio_i   <= gpio_in;

    soc_inst: entity work.soc
        generic map (
            INSTR_DEPTH => 8192,   -- 32 KiB Programm (BRAM-Groesse siehe README)
            DATA_DEPTH  => 4096,   -- 16 KiB Daten-RAM
            INIT_FILE   => "program.mem",
            DATA_INIT   => "data.mem"
        )
        port map (
            clk      => clk,
            rst      => rst,
            uart_txd => uart_txd,
            uart_rxd => uart_rxd,
            gpio_out => gpio_out,
            gpio_in  => gpio_i,
            pwm_out  => pwm,
            pc_debug => open,
            dbg_uart_state => open, dbg_uart_cnt => open, dbg_uart_div => open
        );

end architecture rtl;
