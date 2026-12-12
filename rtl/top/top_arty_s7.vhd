-- GreenGemCPU - Top-Level fuer Digilent Arty S7-50 (Test-/Entwicklungsboard)
-- 100 MHz Systemtakt, Reset ueber BTN0 (aktiv high), USB-UART (FTDI) an A9/D10.
-- LED0..3 = GPIO[3:0], SW0..3 -> GPIO_IN[3:0], PWM an PMOD JA Pin 1,
-- GPIO[7:4] an PMOD JA Pins 2..4 (Schritt-/Richtungssignale der Anlage).

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity top_arty_s7 is
    port (
        clk100   : in  std_logic;                     -- E3
        btn      : in  std_logic_vector(3 downto 0);  -- D9, C9, B9, B8
        sw       : in  std_logic_vector(3 downto 0);   -- A8, C11, C10, A10
        led      : out std_logic_vector(3 downto 0); -- H5, J5, T9, T10
        ja       : out std_logic_vector(3 downto 0); -- J17, J18, K1, K2 (PMOD JA)
        uart_txd : out std_logic;                     -- D10 (FPGA -> PC)
        uart_rxd : in  std_logic;                      -- A9  (PC -> FPGA)
        pwm      : out std_logic                      -- J17 (PMOD JA Pin 1)
    );
end entity top_arty_s7;

architecture rtl of top_arty_s7 is
    signal rst      : std_logic;
    signal gpio_out : std_logic_vector(31 downto 0);
    signal gpio_in  : std_logic_vector(31 downto 0);
begin

    rst <= btn(0);

    gpio_in(3 downto 0)  <= sw;
    gpio_in(31 downto 4) <= (others => '0');

    led <= gpio_out(3 downto 0);
    ja  <= gpio_out(7 downto 4);

    soc_inst: entity work.soc
        generic map (
            INSTR_DEPTH => 8192,   -- 32 KiB Programm
            DATA_DEPTH  => 4096,   -- 16 KiB Daten-RAM
            INIT_FILE   => "program.mem",
            DATA_INIT   => "data.mem"
        )
        port map (
            clk      => clk100,
            rst      => rst,
            uart_txd => uart_txd,
            uart_rxd => uart_rxd,
            gpio_out => gpio_out,
            gpio_in  => gpio_in,
            pwm_out  => pwm,
            pc_debug => open,
            dbg_uart_state => open, dbg_uart_cnt => open, dbg_uart_div => open
        );

end architecture rtl;
