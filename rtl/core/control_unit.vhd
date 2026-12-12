-- GreenGemCPU - Steuerwerk (Decode)
-- Dekodiert Opcode/Funktion zu Steuerwort ctrl_t (siehe mips_pkg).
-- Reine Kombinatorik. rs wird fuer COP0 (mfc0/mtc0) und REGIMM (bltz/bgez) gebraucht.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mips_pkg.all;

entity control_unit is
    port (
        opcode : in  std_logic_vector(5 downto 0);
        funct  : in  std_logic_vector(5 downto 0);
        rs     : in  std_logic_vector(4 downto 0);
        rt     : in  std_logic_vector(4 downto 0);
        ctrl   : out ctrl_t
    );
end entity control_unit;

architecture rtl of control_unit is
begin

    process (opcode, funct, rs, rt)
        variable c : ctrl_t;
    begin
        c := CTRL_NOP;
        c.valid := '1';

        case opcode is
            when OP_RTYPE =>
                c.reg_dst := '1';
                c.wb_src  := WB_ALU;
                c.reg_write := '1';
                case funct is
                    when FN_SLL  => c.alu_op := ALU_SLL;  c.alu_src := '1';
                    when FN_SRL  => c.alu_op := ALU_SRL;  c.alu_src := '1';
                    when FN_SRA  => c.alu_op := ALU_SRA;  c.alu_src := '1';
                    when FN_SLLV => c.alu_op := ALU_SLLV;
                    when FN_SRLV => c.alu_op := ALU_SRLV;
                    when FN_SRAV => c.alu_op := ALU_SRAV;
                    when FN_JR   => c.jump_reg := '1'; c.reg_write := '0';
                    when FN_JALR => c.jump_reg := '1'; c.wb_src := WB_PC4; -- Link in rd (Default $ra)
                    when FN_MFHI => c.alu_op := ALU_MFHI;
                    when FN_MFLO => c.alu_op := ALU_MFLO;
                    when FN_MTHI => c.alu_op := ALU_MTHI; c.reg_write := '0';
                    when FN_MTLO => c.alu_op := ALU_MTLO; c.reg_write := '0';
                    when FN_MULT => c.alu_op := ALU_MULT; c.reg_write := '0';
                    when FN_MULTU=> c.alu_op := ALU_MULTU;c.reg_write := '0';
                    when FN_DIV  => c.alu_op := ALU_DIV;   c.reg_write := '0';
                    when FN_DIVU => c.alu_op := ALU_DIVU;  c.reg_write := '0';
                    when FN_ADD  => c.alu_op := ALU_ADD;
                    when FN_ADDU => c.alu_op := ALU_ADDU;
                    when FN_SUB  => c.alu_op := ALU_SUB;
                    when FN_SUBU => c.alu_op := ALU_SUBU;
                    when FN_AND  => c.alu_op := ALU_AND;
                    when FN_OR   => c.alu_op := ALU_OR;
                    when FN_XOR  => c.alu_op := ALU_XOR;
                    when FN_NOR  => c.alu_op := ALU_NOR;
                    when FN_SLT  => c.alu_op := ALU_SLT;
                    when FN_SLTU => c.alu_op := ALU_SLTU;
                    when FN_SYSCALL =>
                        null; -- vorerst als NOP behandelt
                    when others =>
                        c.valid := '0';
                end case;

            when OP_J =>
                c.jump := '1';

            when OP_JAL =>
                c.jump := '1';
                c.reg_write := '1';
                c.link      := '1';   -- Schreibziel fest $ra (31)
                c.wb_src    := WB_PC4;

            when OP_BEQ  => c.branch := BR_BEQ;  c.alu_op := ALU_SUB;
            when OP_BNE  => c.branch := BR_BNE;  c.alu_op := ALU_SUB;
            when OP_BLEZ => c.branch := BR_BLEZ; c.alu_op := ALU_SUB;
            when OP_BGTZ => c.branch := BR_BGTZ; c.alu_op := ALU_SUB;
            when OP_REGIMM =>
                c.alu_op := ALU_SUB;
                if rt = "00000" then
                    c.branch := BR_BLTZ;
                elsif rt = "00001" then
                    c.branch := BR_BGEZ;
                else
                    c.valid := '0';
                end if;

            when OP_ADDI  => c.alu_op := ALU_ADD;  c.alu_src := '1'; c.reg_write := '1'; c.reg_dst := '0';
            when OP_ADDIU => c.alu_op := ALU_ADD;  c.alu_src := '1'; c.reg_write := '1'; c.reg_dst := '0';
            when OP_SLTI  => c.alu_op := ALU_SLT;  c.alu_src := '1'; c.reg_write := '1'; c.reg_dst := '0';
            when OP_SLTIU => c.alu_op := ALU_SLTU; c.alu_src := '1'; c.reg_write := '1'; c.reg_dst := '0';
            when OP_ANDI  => c.alu_op := ALU_AND;  c.alu_src := '1'; c.imm_zero := '1'; c.reg_write := '1'; c.reg_dst := '0';
            when OP_ORI   => c.alu_op := ALU_OR;   c.alu_src := '1'; c.imm_zero := '1'; c.reg_write := '1'; c.reg_dst := '0';
            when OP_XORI  => c.alu_op := ALU_XOR;  c.alu_src := '1'; c.imm_zero := '1'; c.reg_write := '1'; c.reg_dst := '0';
            when OP_LUI   => c.alu_op := ALU_LUI;  c.alu_src := '1'; c.imm_zero := '1'; c.reg_write := '1'; c.reg_dst := '0';

            when OP_LW =>
                c.alu_op := ALU_ADD; c.alu_src := '1';
                c.mem_read := '1'; c.load_type := LD_LW;
                c.reg_write := '1'; c.wb_src := WB_MEM; c.reg_dst := '0';
            when OP_LH =>
                c.alu_op := ALU_ADD; c.alu_src := '1';
                c.mem_read := '1'; c.load_type := LD_LH;
                c.reg_write := '1'; c.wb_src := WB_MEM; c.reg_dst := '0';
            when OP_LHU =>
                c.alu_op := ALU_ADD; c.alu_src := '1';
                c.mem_read := '1'; c.load_type := LD_LHU;
                c.reg_write := '1'; c.wb_src := WB_MEM; c.reg_dst := '0';
            when OP_LB =>
                c.alu_op := ALU_ADD; c.alu_src := '1';
                c.mem_read := '1'; c.load_type := LD_LB;
                c.reg_write := '1'; c.wb_src := WB_MEM; c.reg_dst := '0';
            when OP_LBU =>
                c.alu_op := ALU_ADD; c.alu_src := '1';
                c.mem_read := '1'; c.load_type := LD_LBU;
                c.reg_write := '1'; c.wb_src := WB_MEM; c.reg_dst := '0';
            when OP_SW =>
                c.alu_op := ALU_ADD; c.alu_src := '1';
                c.mem_write := '1'; c.store_type := ST_SW;
            when OP_SH =>
                c.alu_op := ALU_ADD; c.alu_src := '1';
                c.mem_write := '1'; c.store_type := ST_SH;
            when OP_SB =>
                c.alu_op := ALU_ADD; c.alu_src := '1';
                c.mem_write := '1'; c.store_type := ST_SB;

            when OP_COP0 =>
                if rs = "10000" and funct = "011000" then
                    c.eret := '1'; -- eret (0x42000018)
                elsif rs = "00000" then
                    c.mfc0 := '1'; -- mfc0 rt, rd
                    c.reg_write := '1'; c.reg_dst := '0'; c.wb_src := WB_ALU;
                elsif rs = "00100" then
                    c.mtc0 := '1'; -- mtc0 rt, rd
                else
                    c.valid := '0';
                end if;

            when others =>
                c.valid := '0';
        end case;

        ctrl <= c;
    end process;

end architecture rtl;
