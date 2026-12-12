-- GreenGemCPU - SoC-Top (FPGA-unabhaengig)
-- Verbindet MIPS-Pipeline-Kern mit Instruktions-/Datenspeicher und den
-- MMIO-Peripheriebloecken (UART, GPIO, Timer/PWM).
--
-- Adressraum (Datenbus):
--   0x0000_0000 .. 0x0000_3FFF  Daten-RAM (16 KiB, Groesse ueber Generic)
--   0x1000_0000                UART   (DATA/STATUS/DIV)
--   0x1000_0010                GPIO   (OUT/IN)
--   0x1000_0020                Timer/PWM (CTRL/PERIOD/DUTY/COUNT)
--   0x1000_0030                IRQ-Status
-- Instruktionsspeicher separat (Harvard), Reset-Vektor 0x0, IRQ-Vektor 0x80.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mips_pkg.all;

entity soc is
    generic (
        INSTR_DEPTH : natural := 8192;          -- Worte
        DATA_DEPTH  : natural := 4096;          -- Worte (16 KiB)
        INIT_FILE   : string  := "program.mem";
        DATA_INIT   : string  := "data.mem"
    );
    port (
        clk       : in  std_logic;
        rst       : in  std_logic;
        uart_txd  : out std_logic;
        uart_rxd  : in  std_logic;
        gpio_out  : out std_logic_vector(31 downto 0);
        gpio_in   : in  std_logic_vector(31 downto 0);
        pwm_out   : out std_logic;
        pc_debug  : out std_logic_vector(31 downto 0);
        dbg_uart_state : out std_logic_vector(1 downto 0);
        dbg_uart_cnt   : out std_logic_vector(31 downto 0);
        dbg_uart_div   : out std_logic_vector(31 downto 0)
    );
end entity soc;

architecture rtl of soc is

    -- CPU <-> Speicher
    signal imem_addr    : std_logic_vector(31 downto 0);
    signal imem_rd      : std_logic_vector(31 downto 0);
    signal dmem_addr    : std_logic_vector(31 downto 0);
    signal dmem_re      : std_logic;
    signal dmem_rd      : std_logic_vector(31 downto 0);
    signal dmem_wr_addr : std_logic_vector(31 downto 0);
    signal dmem_we      : std_logic;
    signal dmem_be      : std_logic_vector(3 downto 0);
    signal dmem_wdata   : std_logic_vector(31 downto 0);

    -- Adressdekodierung
    signal is_ram_wr    : std_logic;
    signal sel_uart_rd  : std_logic;
    signal sel_gpio_rd  : std_logic;
    signal sel_timer_rd : std_logic;
    signal sel_irq_rd   : std_logic;
    signal sel_uart_wr  : std_logic;
    signal sel_gpio_wr  : std_logic;
    signal sel_timer_wr : std_logic;

    signal ram_rd       : std_logic_vector(31 downto 0);
    signal uart_rdata   : std_logic_vector(31 downto 0);
    signal gpio_rdata   : std_logic_vector(31 downto 0);
    signal timer_rdata  : std_logic_vector(31 downto 0);
    signal timer_irq    : std_logic;

    -- MMIO-Lesewert wird am EX/MEM-Uebergang gelatcht (Peripherie-Rdata ist
    -- kombinatorisch aus der EX-Adresse; im MEM-Zyklus zaehlt der gelatchte Wert)
    signal is_mmio_rd_d : std_logic := '0';
    signal mmio_latch   : std_logic_vector(31 downto 0) := (others => '0');

    signal offs_uart  : std_logic_vector(3 downto 0);
    signal offs_gpio  : std_logic_vector(3 downto 0);
    signal offs_timer : std_logic_vector(3 downto 0);
    signal uart_dbg_state : std_logic_vector(1 downto 0);
    signal uart_dbg_cnt : std_logic_vector(31 downto 0);
    signal uart_dbg_div : std_logic_vector(31 downto 0);

begin

    cpu_inst: entity work.mips_cpu
        port map (
            clk => clk, rst => rst, irq => timer_irq,
            imem_addr => imem_addr, imem_rd => imem_rd,
            dmem_addr => dmem_addr, dmem_re => dmem_re, dmem_rd => dmem_rd,
            dmem_wr_addr => dmem_wr_addr, dmem_we => dmem_we,
            dmem_be => dmem_be, dmem_wr_data => dmem_wdata,
            pc_out => pc_debug,
            dbg_if_id_instr => open, dbg_id_jump => open,
            dbg_stall => open, dbg_next_pc => open, dbg_branch => open,
            dbg_jr => open, dbg_irq_take => open
        );

    imem_inst: entity work.instr_mem
        generic map (DEPTH => INSTR_DEPTH, INIT_FILE => INIT_FILE)
        port map (clk => clk, addr => imem_addr, rd => imem_rd);

    -- RAM selektiert, wenn Adresse unterhalb der MMIO-Ebene liegt
    is_ram_wr <= '1' when dmem_wr_addr(31 downto 14) = x"0000" else '0';

    dmem_inst: entity work.data_mem
        generic map (DEPTH => DATA_DEPTH, INIT_FILE => DATA_INIT)
        port map (
            clk => clk,
            raddr => dmem_addr,
            rd    => ram_rd,
            wen   => dmem_we and is_ram_wr,
            waddr => dmem_wr_addr,
            be    => dmem_be,
            wdata => dmem_wdata
        );

    -- MMIO-Dekodierung (Lese Seite, Adresse in EX; nur bei aktivem Lesezugriff)
    sel_uart_rd  <= '1' when dmem_re = '1' and dmem_addr(31 downto 4) = x"1000000" else '0';
    sel_gpio_rd  <= '1' when dmem_re = '1' and dmem_addr(31 downto 4) = x"1000001" else '0';
    sel_timer_rd <= '1' when dmem_re = '1' and dmem_addr(31 downto 4) = x"1000002" else '0';
    sel_irq_rd   <= '1' when dmem_re = '1' and dmem_addr(31 downto 4) = x"1000003" else '0';

    -- MMIO-Dekodierung (Schreib Seite, Adresse in MEM)
    sel_uart_wr  <= '1' when dmem_wr_addr(31 downto 4) = x"1000000" else '0';
    sel_gpio_wr  <= '1' when dmem_wr_addr(31 downto 4) = x"1000001" else '0';
    sel_timer_wr <= '1' when dmem_wr_addr(31 downto 4) = x"1000002" else '0';

    -- Lese-Mux: RAM direkt (BRAM, synchron), MMIO ueber Latch
    dmem_rd <= mmio_latch when is_mmio_rd_d = '1' else ram_rd;

    -- Latch des MMIO-Lesewerts am Takt
    latch_proc: process (clk)
    begin
        if rising_edge(clk) then
            if dmem_re = '1' and dmem_addr(31 downto 28) = x"1" then
                is_mmio_rd_d <= '1';
            else
                is_mmio_rd_d <= '0';
            end if;
            if dmem_re = '1' and dmem_addr(31 downto 28) = x"1" then
                case dmem_addr(31 downto 4) is
                    when x"1000000" => mmio_latch <= uart_rdata;
                    when x"1000001" => mmio_latch <= gpio_rdata;
                    when x"1000002" => mmio_latch <= timer_rdata;
                    when x"1000003" => mmio_latch <= (0 => timer_irq, others => '0');
                    when others    => mmio_latch <= (others => '0');
                end case;
            end if;
        end if;
    end process latch_proc;

    offs_uart  <= dmem_wr_addr(3 downto 0) when sel_uart_wr = '1'  else dmem_addr(3 downto 0);
    offs_gpio  <= dmem_wr_addr(3 downto 0) when sel_gpio_wr = '1'  else dmem_addr(3 downto 0);
    offs_timer <= dmem_wr_addr(3 downto 0) when sel_timer_wr = '1' else dmem_addr(3 downto 0);

    uart_inst: entity work.uart
        port map (
            clk => clk, rst => rst,
            sel => sel_uart_rd or sel_uart_wr,
            offs => offs_uart,
            we   => dmem_we and sel_uart_wr,
            wdata => dmem_wdata,
            rdata => uart_rdata,
            txd => uart_txd,
            rxd => uart_rxd,
            dbg_state => uart_dbg_state,
            dbg_cnt => uart_dbg_cnt,
            dbg_div => uart_dbg_div
        );

    dbg_uart_state <= uart_dbg_state;
    dbg_uart_cnt   <= uart_dbg_cnt;
    dbg_uart_div   <= uart_dbg_div;

    gpio_inst: entity work.gpio
        port map (
            clk => clk, rst => rst,
            sel => sel_gpio_rd or sel_gpio_wr,
            offs => offs_gpio,
            we   => dmem_we and sel_gpio_wr,
            wdata => dmem_wdata,
            rdata => gpio_rdata,
            pins_out => gpio_out,
            pins_in  => gpio_in
        );

    timer_inst: entity work.timer_pwm
        port map (
            clk => clk, rst => rst,
            sel => sel_timer_rd or sel_timer_wr,
            offs => offs_timer,
            we   => dmem_we and sel_timer_wr,
            wdata => dmem_wdata,
            rdata => timer_rdata,
            pwm => pwm_out,
            irq => timer_irq
        );

end architecture rtl;
