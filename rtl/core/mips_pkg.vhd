-- GreenGemCPU - gemeinsamen Konstanten und Typen fuer den MIPS-kompatiblen Kern
-- ISA-Subset: MIPS-I aehnlich, 32 Bit, ohne Branch-Delay-Slot
-- (Verzweigungen wirken sofort; das vereinfacht Pipeline und Interrupt-Logik.
--  Das eigene Assembler-/Compiler-Ziel muss das beruecksichtigen.)

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package mips_pkg is

    -- Opcodes (bits 31..26)
    constant OP_RTYPE : std_logic_vector(5 downto 0) := "000000";
    constant OP_J     : std_logic_vector(5 downto 0) := "000010";
    constant OP_JAL   : std_logic_vector(5 downto 0) := "000011";
    constant OP_BEQ   : std_logic_vector(5 downto 0) := "000100";
    constant OP_BNE   : std_logic_vector(5 downto 0) := "000101";
    constant OP_BLEZ  : std_logic_vector(5 downto 0) := "000110";
    constant OP_BGTZ  : std_logic_vector(5 downto 0) := "000111";
    constant OP_ADDI  : std_logic_vector(5 downto 0) := "001000";
    constant OP_ADDIU : std_logic_vector(5 downto 0) := "001001";
    constant OP_SLTI  : std_logic_vector(5 downto 0) := "001010";
    constant OP_SLTIU : std_logic_vector(5 downto 0) := "001011";
    constant OP_ANDI  : std_logic_vector(5 downto 0) := "001100";
    constant OP_ORI   : std_logic_vector(5 downto 0) := "001101";
    constant OP_XORI  : std_logic_vector(5 downto 0) := "001110";
    constant OP_LUI   : std_logic_vector(5 downto 0) := "001111";
    constant OP_LB    : std_logic_vector(5 downto 0) := "100000";
    constant OP_LH    : std_logic_vector(5 downto 0) := "100001";
    constant OP_LW    : std_logic_vector(5 downto 0) := "100011";
    constant OP_LBU   : std_logic_vector(5 downto 0) := "100100";
    constant OP_LHU   : std_logic_vector(5 downto 0) := "100101";
    constant OP_SB    : std_logic_vector(5 downto 0) := "101000";
    constant OP_SH    : std_logic_vector(5 downto 0) := "101001";
    constant OP_SW    : std_logic_vector(5 downto 0) := "101011";
    constant OP_COP0  : std_logic_vector(5 downto 0) := "010000";
    constant OP_REGIMM: std_logic_vector(5 downto 0) := "000001"; -- bltz/bgez

    -- R-Type Funktionen (bits 5..0)
    constant FN_SLL   : std_logic_vector(5 downto 0) := "000000";
    constant FN_SRL   : std_logic_vector(5 downto 0) := "000010";
    constant FN_SRA   : std_logic_vector(5 downto 0) := "000011";
    constant FN_SLLV  : std_logic_vector(5 downto 0) := "000100";
    constant FN_SRLV  : std_logic_vector(5 downto 0) := "000110";
    constant FN_SRAV  : std_logic_vector(5 downto 0) := "000111";
    constant FN_JR    : std_logic_vector(5 downto 0) := "001000";
    constant FN_JALR  : std_logic_vector(5 downto 0) := "001001";
    constant FN_SYSCALL: std_logic_vector(5 downto 0) := "001100";
    constant FN_MFHI  : std_logic_vector(5 downto 0) := "010000";
    constant FN_MTHI  : std_logic_vector(5 downto 0) := "010001";
    constant FN_MFLO  : std_logic_vector(5 downto 0) := "010010";
    constant FN_MTLO  : std_logic_vector(5 downto 0) := "010011";
    constant FN_MULT  : std_logic_vector(5 downto 0) := "011000";
    constant FN_MULTU : std_logic_vector(5 downto 0) := "011001";
    constant FN_DIV   : std_logic_vector(5 downto 0) := "011010";
    constant FN_DIVU  : std_logic_vector(5 downto 0) := "011011";
    constant FN_ADD   : std_logic_vector(5 downto 0) := "100000";
    constant FN_ADDU  : std_logic_vector(5 downto 0) := "100001";
    constant FN_SUB   : std_logic_vector(5 downto 0) := "100010";
    constant FN_SUBU  : std_logic_vector(5 downto 0) := "100011";
    constant FN_AND   : std_logic_vector(5 downto 0) := "100100";
    constant FN_OR    : std_logic_vector(5 downto 0) := "100101";
    constant FN_XOR   : std_logic_vector(5 downto 0) := "100110";
    constant FN_NOR   : std_logic_vector(5 downto 0) := "100111";
    constant FN_SLT   : std_logic_vector(5 downto 0) := "101010";
    constant FN_SLTU  : std_logic_vector(5 downto 0) := "101011";

    -- COP0 Register (Index = rd-Feld)
    constant CP0_STATUS : std_logic_vector(4 downto 0) := "01100"; -- 12
    constant CP0_CAUSE  : std_logic_vector(4 downto 0) := "01101"; -- 13
    constant CP0_EPC    : std_logic_vector(4 downto 0) := "01110"; -- 14

    -- Status-Bits
    constant STATUS_IE  : integer := 0;  -- Interrupt Enable
    constant STATUS_EXL : integer := 1;  -- Exception Level (sperrt weitere IRQs)
    -- Cause-Bits
    constant CAUSE_IP0 : integer := 8;    -- Interrupt-Pending (Timer/UART)

    -- ALU-Operationen
    constant ALU_ADD  : std_logic_vector(4 downto 0) := "00000";
    constant ALU_ADDU : std_logic_vector(4 downto 0) := "00001";
    constant ALU_SUB  : std_logic_vector(4 downto 0) := "00010";
    constant ALU_SUBU : std_logic_vector(4 downto 0) := "00011";
    constant ALU_AND  : std_logic_vector(4 downto 0) := "00100";
    constant ALU_OR   : std_logic_vector(4 downto 0) := "00101";
    constant ALU_XOR  : std_logic_vector(4 downto 0) := "00110";
    constant ALU_NOR  : std_logic_vector(4 downto 0) := "00111";
    constant ALU_SLT  : std_logic_vector(4 downto 0) := "01000";
    constant ALU_SLTU : std_logic_vector(4 downto 0) := "01001";
    constant ALU_SLL  : std_logic_vector(4 downto 0) := "01010";
    constant ALU_SRL  : std_logic_vector(4 downto 0) := "01011";
    constant ALU_SRA  : std_logic_vector(4 downto 0) := "01100";
    constant ALU_SLLV : std_logic_vector(4 downto 0) := "01101";
    constant ALU_SRLV : std_logic_vector(4 downto 0) := "01110";
    constant ALU_SRAV : std_logic_vector(4 downto 0) := "01111";
    constant ALU_LUI  : std_logic_vector(4 downto 0) := "10000";
    constant ALU_MFHI : std_logic_vector(4 downto 0) := "10001";
    constant ALU_MFLO : std_logic_vector(4 downto 0) := "10010";
    constant ALU_MTHI : std_logic_vector(4 downto 0) := "10011";
    constant ALU_MTLO : std_logic_vector(4 downto 0) := "10100";
    constant ALU_MULT : std_logic_vector(4 downto 0) := "10101";
    constant ALU_MULTU: std_logic_vector(4 downto 0) := "10110";
    constant ALU_DIV  : std_logic_vector(4 downto 0) := "10111";
    constant ALU_DIVU : std_logic_vector(4 downto 0) := "11000";

    -- Branch-Arten (in EX ausgewertet)
    constant BR_NONE : std_logic_vector(2 downto 0) := "000";
    constant BR_BEQ  : std_logic_vector(2 downto 0) := "001";
    constant BR_BNE  : std_logic_vector(2 downto 0) := "010";
    constant BR_BLEZ : std_logic_vector(2 downto 0) := "011";
    constant BR_BGTZ : std_logic_vector(2 downto 0) := "100";
    constant BR_BLTZ : std_logic_vector(2 downto 0) := "101";
    constant BR_BGEZ : std_logic_vector(2 downto 0) := "110";

    -- Load/Store-Arten
    constant LD_NONE : std_logic_vector(2 downto 0) := "000";
    constant LD_LW   : std_logic_vector(2 downto 0) := "001";
    constant LD_LH   : std_logic_vector(2 downto 0) := "010";
    constant LD_LHU  : std_logic_vector(2 downto 0) := "011";
    constant LD_LB   : std_logic_vector(2 downto 0) := "100";
    constant LD_LBU  : std_logic_vector(2 downto 0) := "101";
    constant ST_NONE : std_logic_vector(1 downto 0) := "00";
    constant ST_SW   : std_logic_vector(1 downto 0) := "01";
    constant ST_SH   : std_logic_vector(1 downto 0) := "10";
    constant ST_SB   : std_logic_vector(1 downto 0) := "11";

    -- WB-Quelle
    constant WB_ALU : std_logic_vector(1 downto 0) := "00";
    constant WB_MEM : std_logic_vector(1 downto 0) := "01";
    constant WB_PC4 : std_logic_vector(1 downto 0) := "10"; -- Link-Adresse (jal/jalr)

    -- Steuerwort der Decode-Stufe (ID) als Record
    type ctrl_t is record
        reg_dst   : std_logic;              -- '1' -> rd, '0' -> rt
        alu_src   : std_logic;              -- '1' -> immediate
        imm_zero  : std_logic;              -- '1' -> zero-extend (andi/ori/xori/lui)
        alu_op    : std_logic_vector(4 downto 0);
        mem_read  : std_logic;
        mem_write : std_logic;
        load_type : std_logic_vector(2 downto 0);
        store_type: std_logic_vector(1 downto 0);
        wb_src    : std_logic_vector(1 downto 0);
        reg_write : std_logic;
        branch    : std_logic_vector(2 downto 0); -- BR_*
        jump      : std_logic;              -- j/jal (in ID aufgeloest)
        jump_reg  : std_logic;              -- jr/jalr (in EX aufgeloest)
        eret      : std_logic;              -- eret (in ID aufgeloest)
        mfc0      : std_logic;              -- cp0-Register lesen
        mtc0      : std_logic;              -- cp0-Register schreiben
        link      : std_logic;              -- '1' -> Schreibziel ist $ra (jal)
        valid     : std_logic;              -- '0' = Bubble/NOP
    end record;

    constant CTRL_NOP : ctrl_t := (
        reg_dst   => '0',
        alu_src   => '0',
        imm_zero  => '0',
        alu_op    => ALU_ADD,
        mem_read  => '0',
        mem_write => '0',
        load_type => LD_NONE,
        store_type=> ST_NONE,
        wb_src    => WB_ALU,
        reg_write => '0',
        branch    => BR_NONE,
        jump      => '0',
        jump_reg  => '0',
        eret      => '0',
        mfc0      => '0',
        mtc0      => '0',
        link      => '0',
        valid     => '0'
    );

    -- Speicheradressen
    constant RESET_VECTOR : std_logic_vector(31 downto 0) := x"00000000";
    constant IRQ_VECTOR   : std_logic_vector(31 downto 0) := x"00000080";

    -- MMIO-Adressen (Datenbus des SoC), 16-Byte-Bloecke ab 0x1000_0000
    constant ADDR_UART_DATA    : std_logic_vector(31 downto 0) := x"10000000"; -- W: TX-Byte, R: RX-Byte
    constant ADDR_UART_STATUS  : std_logic_vector(31 downto 0) := x"10000004"; -- R: bit0 rx_valid, bit1 tx_busy
    constant ADDR_UART_DIV     : std_logic_vector(31 downto 0) := x"10000008"; -- R/W: Takte pro Bit
    constant ADDR_GPIO_OUT     : std_logic_vector(31 downto 0) := x"10000010"; -- W/R: Ausgangsregister
    constant ADDR_GPIO_IN      : std_logic_vector(31 downto 0) := x"10000014"; -- R: Eingaenge
    constant ADDR_TIMER_CTRL   : std_logic_vector(31 downto 0) := x"10000020"; -- R/W: bit0 enable, bit1 irq_en
    constant ADDR_TIMER_PERIOD : std_logic_vector(31 downto 0) := x"10000024"; -- R/W: Periode in Takten
    constant ADDR_TIMER_DUTY   : std_logic_vector(31 downto 0) := x"10000028"; -- R/W: PWM High-Zeit
    constant ADDR_TIMER_COUNT  : std_logic_vector(31 downto 0) := x"1000002C"; -- R: Zaehler, W: IRQ quittieren
    constant ADDR_IRQ_STATUS   : std_logic_vector(31 downto 0) := x"10000030"; -- R: bit0 Timer-IRQ
    constant MMIO_BASE         : std_logic_vector(31 downto 0) := x"10000000";

    function sign_ext16(s : std_logic_vector(15 downto 0)) return std_logic_vector;
    function sign_ext8(s : std_logic_vector(7 downto 0)) return std_logic_vector;

end package mips_pkg;

package body mips_pkg is

    function sign_ext16(s : std_logic_vector(15 downto 0)) return std_logic_vector is
    begin
        return s(15) & s(15) & s(15) & s(15) & s(15) & s(15) & s(15) & s(15) &
               s(15) & s(15) & s(15) & s(15) & s(15) & s(15) & s(15) & s(15) & s;
    end function;

    function sign_ext8(s : std_logic_vector(7 downto 0)) return std_logic_vector is
    begin
        return s(7) & s(7) & s(7) & s(7) & s(7) & s(7) & s(7) & s(7) &
               s(7) & s(7) & s(7) & s(7) & s(7) & s(7) & s(7) & s(7) &
               s(7) & s(7) & s(7) & s(7) & s(7) & s(7) & s(7) & s(7) & s;
    end function;

end package body mips_pkg;
