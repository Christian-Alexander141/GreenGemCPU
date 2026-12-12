-- GreenGemCPU - minimale CP0-Einheit
-- Nur die fuer Interrupt-Handling noetigen Register:
--   Status (12): Bit0 IE (Interrupt Enable), Bit1 EXL (Exception Level)
--   Cause  (13): Bit8 IP0 (Interrupt Pending)
--   EPC    (14): Exception-PC (Ruecksprungadresse)
-- Schreibzugriff: mtc0 (aus EX), Interrupt-Annahme und eret (aus ID/EX-Logik).

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mips_pkg.all;

entity cp0 is
    port (
        clk        : in  std_logic;
        rst        : in  std_logic;
        -- Lesen (kombinatorisch, Index = rd-Feld des Befehls)
        rd_index   : in  std_logic_vector(4 downto 0);
        rd_data    : out std_logic_vector(31 downto 0);
        -- mtc0 aus EX-Stufe
        we_mtc0    : in  std_logic;
        mtc0_index : in  std_logic_vector(4 downto 0);
        mtc0_data  : in  std_logic_vector(31 downto 0);
        -- Interrupt-Annahme (aus EX-Stufe)
        irq_take   : in  std_logic;
        epc_in     : in  std_logic_vector(31 downto 0);
        -- eret (aus ID-Stufe)
        eret       : in  std_logic;
        -- Status fuer Interrupt-Entscheidung
        status     : out std_logic_vector(31 downto 0);
        cause      : out std_logic_vector(31 downto 0);
        epc        : out std_logic_vector(31 downto 0)
    );
end entity cp0;

architecture rtl of cp0 is
    signal status_r : std_logic_vector(31 downto 0) := (others => '0');
    signal cause_r  : std_logic_vector(31 downto 0) := (others => '0');
    signal epc_r    : std_logic_vector(31 downto 0) := (others => '0');
begin

    status <= status_r;
    cause  <= cause_r;
    epc    <= epc_r;

    -- kombinatorisches Lesen
    with rd_index select rd_data <=
        status_r when CP0_STATUS,
        cause_r  when CP0_CAUSE,
        epc_r    when CP0_EPC,
        (others => '0') when others;

    process (clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                status_r <= (others => '0');
                cause_r  <= (others => '0');
                epc_r    <= (others => '0');
            else
                -- mtc0 zuerst: bei gleichzeitigem irq_take/eret gewinnt die
                -- letzte Signalzuweisung (VHDL), also irq_take bzw. eret.
                if we_mtc0 = '1' then
                    case mtc0_index is
                        when CP0_STATUS => status_r <= mtc0_data;
                        when CP0_CAUSE  => cause_r  <= mtc0_data;
                        when CP0_EPC    => epc_r    <= mtc0_data;
                        when others     => null;
                    end case;
                end if;
                -- Interrupt-Annahme hat Vorrang vor mtc0
                if irq_take = '1' then
                    epc_r              <= epc_in;
                    cause_r(CAUSE_IP0) <= '1';
                    status_r(STATUS_EXL) <= '1';
                elsif eret = '1' then
                    -- eret clears only EXL; IP0 stays pending until
                    -- acknowledged via mtc0 to Cause (or IRQ source)
                    status_r(STATUS_EXL) <= '0';
                end if;
            end if;
        end if;
    end process;

end architecture rtl;
