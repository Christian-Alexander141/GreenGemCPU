-- GreenGemCPU - UART-Block (Diagnose/Test)
-- Register (Offset innerhalb 0x1000_0000):
--   0x0 DATA   : W = TX-Byte (Start, falls TX frei); R = RX-Byte (loescht rx_valid)
--   0x4 STATUS : R = bit0 rx_valid, bit1 tx_busy
--   0x8 DIV    : R/W = Takte pro Bit (Default CLK_FREQ_HZ/BAUD)
-- 8N1, LSB zuerst.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity uart is
    generic (
        CLK_FREQ_HZ : natural := 100_000_000;
        BAUD        : natural := 115_200
    );
    port (
        clk    : in  std_logic;
        rst    : in  std_logic;
        -- Bus-Seite
        sel    : in  std_logic;                      -- Block selektiert
        offs   : in  std_logic_vector(3 downto 0);  -- addr(3:0)
        we     : in  std_logic;
        wdata  : in  std_logic_vector(31 downto 0);
        rdata  : out std_logic_vector(31 downto 0);
        -- Leitungen
        txd    : out std_logic;
        rxd    : in  std_logic;
        dbg_state : out std_logic_vector(1 downto 0);
        dbg_cnt   : out std_logic_vector(31 downto 0);
        dbg_div   : out std_logic_vector(31 downto 0)
    );
end entity uart;

architecture rtl of uart is
    signal div_reg   : std_logic_vector(31 downto 0) := std_logic_vector(to_unsigned(CLK_FREQ_HZ / BAUD, 32));
    -- TX
    type tx_state_t is (TX_IDLE, TX_START, TX_DATA, TX_STOP);
    signal tx_state  : tx_state_t := TX_IDLE;
    signal tx_shift  : std_logic_vector(7 downto 0) := (others => '0');
    signal tx_cnt    : unsigned(31 downto 0) := (others => '0');
    signal tx_bitcnt : natural range 0 to 9 := 0;
    signal tx_busy   : std_logic := '0';
    -- RX
    type rx_state_t is (RXS_IDLE, RXS_START, RXS_DATA, RXS_STOP);
    signal rx_state  : rx_state_t := RXS_IDLE;
    signal rx_sync   : std_logic_vector(1 downto 0) := "11";
    signal rx_shift  : std_logic_vector(7 downto 0) := (others => '0');
    signal rx_cnt    : unsigned(31 downto 0) := (others => '0');
    signal rx_bitcnt : natural range 0 to 8 := 0;
    signal rx_data   : std_logic_vector(7 downto 0) := (others => '0');
    signal rx_valid  : std_logic := '0';
begin

    dbg_state <= "00" when tx_state = TX_IDLE else
                 "01" when tx_state = TX_START else
                 "10" when tx_state = TX_DATA else "11";
    dbg_cnt <= std_logic_vector(tx_cnt);
    dbg_div <= div_reg;

    txd <= '1' when tx_state = TX_IDLE else
           '0' when tx_state = TX_START else
           tx_shift(0) when tx_state = TX_DATA else
           '1';

    rdata <= x"000000" & rx_data  when offs = x"0" else
             (1 => tx_busy, 0 => rx_valid, others => '0') when offs = x"4" else
             div_reg              when offs = x"8" else
             (others => '0');

    process (clk)
        variable div : unsigned(31 downto 0);
    begin
        if rising_edge(clk) then
            if rst = '1' then
                div_reg  <= std_logic_vector(to_unsigned(CLK_FREQ_HZ / BAUD, 32));
                tx_state <= TX_IDLE;
                tx_busy  <= '0';
                rx_state <= RXS_IDLE;
                rx_valid <= '0';
                rx_sync  <= "11";
                tx_cnt   <= (others => '0');
                rx_cnt   <= (others => '0');
                tx_bitcnt <= 0;
                rx_bitcnt <= 0;
            else
                div := unsigned(div_reg);

                -- Registerschreibzugriff
                if sel = '1' and we = '1' then
                    case offs is
                        when x"0" =>
                            if tx_state = TX_IDLE then
                                tx_shift <= wdata(7 downto 0);
                                tx_state <= TX_START;
                                tx_busy  <= '1';
                                tx_cnt   <= (others => '0');
                                tx_bitcnt <= 0;
                            end if;
                        when x"8" =>
                            div_reg <= wdata;
                        when others =>
                            null;
                    end case;
                end if;

                -- RX-Valid wird durch Lesen von DATA geloescht
                if sel = '1' and we = '0' and offs = x"0" then
                    rx_valid <= '0';
                end if;

                ---------------------------------------------------------------
                -- TX-Engine
                ---------------------------------------------------------------
                case tx_state is
                    when TX_IDLE =>
                        tx_busy <= '0';
                    when TX_START =>
                        if tx_cnt = div - 1 then
                            tx_cnt <= (others => '0');
                            tx_state <= TX_DATA;
                        else
                            tx_cnt <= tx_cnt + 1;
                        end if;
                    when TX_DATA =>
                        if tx_cnt = div - 1 then
                            tx_cnt <= (others => '0');
                            tx_shift <= '0' & tx_shift(7 downto 1);
                            if tx_bitcnt = 7 then
                                tx_state <= TX_STOP;
                                tx_bitcnt <= 0;
                            else
                                tx_bitcnt <= tx_bitcnt + 1;
                            end if;
                        else
                            tx_cnt <= tx_cnt + 1;
                        end if;
                    when TX_STOP =>
                        if tx_cnt = div - 1 then
                            tx_cnt <= (others => '0');
                            tx_state <= TX_IDLE;
                            tx_busy <= '0';
                        else
                            tx_cnt <= tx_cnt + 1;
                        end if;
                end case;

                ---------------------------------------------------------------
                -- RX-Engine ( samples in Bitmitte)
                ---------------------------------------------------------------
                rx_sync <= rx_sync(0) & rxd;

                case rx_state is
                    when RXS_IDLE =>
                        if rx_sync = "10" then -- fallende Flanke = Startbit
                            rx_state <= RXS_START;
                            rx_cnt   <= (others => '0');
                        end if;
                    when RXS_START =>
                        if rx_cnt = (div / 2) - 1 then
                            rx_cnt <= (others => '0');
                            if rx_sync(0) = '0' then -- Startbit bestaetigt
                                rx_state <= RXS_DATA;
                                rx_bitcnt <= 0;
                            else
                                rx_state <= RXS_IDLE;
                            end if;
                        else
                            rx_cnt <= rx_cnt + 1;
                        end if;
                    when RXS_DATA =>
                        if rx_cnt = div - 1 then
                            rx_cnt <= (others => '0');
                            rx_shift <= rx_sync(0) & rx_shift(7 downto 1);
                            if rx_bitcnt = 7 then
                                rx_state <= RXS_STOP;
                            else
                                rx_bitcnt <= rx_bitcnt + 1;
                            end if;
                        else
                            rx_cnt <= rx_cnt + 1;
                        end if;
                    when RXS_STOP =>
                        if rx_cnt = div - 1 then
                            rx_cnt <= (others => '0');
                            rx_state <= RXS_IDLE;
                            if rx_sync(0) = '1' then -- Stopbit ok
                                rx_data  <= rx_shift;
                                rx_valid <= '1';
                            end if;
                        else
                            rx_cnt <= rx_cnt + 1;
                        end if;
                end case;

            end if;
        end if;
    end process;

end architecture rtl;
