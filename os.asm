; ============================================
;  HEX-OS 1.0  —  纯十六进制字节码系统
;  汇编后由 vm.py 执行
; ============================================

start:
  SYS BOOT
  SYS CLS
  PRINT "==============================="
  PRINT "   H E X - O S   v1.0"
  PRINT "   pure hex bytecode system"
  PRINT "==============================="
  SYS NL

menu:
  PRINT "--- MENU ---"
  PRINT "1 TIME   2 CALC   3 RAND"
  PRINT "4 REG    5 HEX2DEC   0 EXIT"
  SYS NL

  IN "> ", R0

  ; 判断选择: 用 SUB 产生零标志
  MOV R1, 1
  MOVREG R7, R0
  SUB R7, R1
  JZ opt_time
  MOV R1, 2
  MOVREG R7, R0
  SUB R7, R1
  JZ opt_calc
  MOV R1, 3
  MOVREG R7, R0
  SUB R7, R1
  JZ opt_rand
  MOV R1, 4
  MOVREG R7, R0
  SUB R7, R1
  JZ opt_reg
  MOV R1, 5
  MOVREG R7, R0
  SUB R7, R1
  JZ opt_h2d
  MOV R1, 0
  MOVREG R7, R0
  SUB R7, R1
  JZ opt_exit
  PRINT "?? unknown"
  JMP menu

opt_time:
  TIME
  PRINT "NOW "
  MOVREG R0, R0
  SYS DECR0
  PRINT ":"
  MOVREG R0, R1
  SYS DECR0
  PRINT ":"
  MOVREG R0, R2
  SYS DECR0
  SYS NL
  JMP menu

opt_calc:
  IN "A=", R2
  IN "B=", R3
  MOVREG R0, R2
  ADD R0, R3
  PRINT "A+B="
  SYS DECR0
  SYS NL
  MOVREG R0, R2
  SUB R0, R3
  PRINT "A-B="
  SYS DECR0
  SYS NL
  JMP menu

opt_rand:
  RAND R5
  PRINT "RAND="
  MOVREG R0, R5
  SYS DECR0
  PRINT "  HEX="
  MOVREG R0, R5
  SYS HEXR0
  SYS NL
  JMP menu

opt_reg:
  PRINT "R0..R3:"
  MOVREG R0, R0
  SYS DECR0
  PRINT " "
  MOVREG R0, R1
  SYS DECR0
  PRINT " "
  MOVREG R0, R2
  SYS DECR0
  PRINT " "
  MOVREG R0, R3
  SYS DECR0
  SYS NL
  JMP menu

opt_h2d:
  IN "HEX(byte)=", R6
  PRINT "DEC="
  MOVREG R0, R6
  SYS DECR0
  SYS NL
  JMP menu

opt_exit:
  PRINT "bye."
  SYS EXIT
  HALT
