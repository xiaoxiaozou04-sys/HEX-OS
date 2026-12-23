# -*- coding: utf-8 -*-
"""HEX-OS 虚拟机：执行纯十六进制字节码程序。
启动时会打印完整的开机自检日志（带时间戳）和错误日志格式。
用法: python3 vm.py program.hex
"""
import sys, time, random, datetime, os

R = [0]*16
MEM = {}
FL = 0
PC = 0
HALTED = False
prog = []
OUT = []

def u8(x): return x & 0xFF
def s8(x): return x-256 if x & 0x80 else x
def ts():
    n=datetime.datetime.now()
    return f"{n.year:04d}年{n.month:02d}月{n.day:02d}日 {n.hour:02d}-{n.minute:02d}-{n.second:02d}"

def fetch():
    global PC
    v=prog[PC] if PC<len(prog) else 0
    PC+=1
    return v

def get_str():
    n=fetch()
    return bytes(fetch() for _ in range(n)).decode('utf-8','replace')

def setfl(v):
    global FL
    FL=(1 if v==0 else 0)|(2 if v>0 else 0)|(4 if v<0 else 0)

# ============ 启动自检日志 ============
def boot_log():
    """打印 HEX-OS 的标准启动日志"""
    n=datetime.datetime.now()
    out=[]
    out.append("Hello CodeWorld")
    out.append("HexOS Copyright (c) 2026 DSH. All rights reserved.")
    # INIT 行
    out.append(f"[INIT] boot sequence started at {ts()}")
    # 逐项初始化
    items=[
      ("CPU registers R0-R15", 0x01),
      ("memory map 0x0000-0xFFFF", 0x02),
      ("stack pointer @0xFE", 0x03),
      ("instruction decoder", 0x04),
      ("system call table", 0x05),
      ("real-time clock", 0x06),
      ("random seed", 0x07),
    ]
    for name,code in items:
        time.sleep(0.03)
        # [OK] 完成项 + 时间戳 + OK code
        out.append(f"[OK] {name} initialized -> 0x{code:02X} at {ts()}")
    out.append(f"[INIT] all systems nominal at {ts()}")
    out.append("")
    sys.stdout.write("\n".join(out)+"\n")
    sys.stdout.flush()

def error_log(code, reason):
    """启动失败时的标准错误日志"""
    sys.stdout.write(f"[ERROR] Code: {code}, err: {reason}  @ {ts()}\n")
    sys.stdout.flush()

def syscall(code):
    global HALTED
    if code==0xE0: OUT.append("\033[2J\033[H")
    elif code==0xE1: OUT.append("\n")
    elif code==0xE2: OUT.append(str(R[0]))
    elif code==0xE3: OUT.append(f"{R[0]:02X}")
    elif code==0xE4: OUT.append(chr(R[0]) if 0<=R[0]<0x110000 else "?")
    elif code==0xE5: boot_log()
    elif code==0xFF: HALTED=True

def step():
    global PC
    op=fetch()
    if op==0x00: HALTED=True
    elif op==0x01: pass
    elif op==0x10: OUT.append(get_str())
    elif op==0x11:
        prompt=get_str(); a=fetch()
        raw=input(prompt).strip()
        try:
            # 含 A-F 则按十六进制，否则十进制
            if any(c in "ABCDEFabcdef" for c in raw):
                R[a]=int(raw,16)&0xFF
            else:
                R[a]=int(raw)&0xFF
        except:
            R[a]=0
    elif op==0x20: a=fetch(); R[a]=fetch()
    elif op==0x21: a=fetch(); b=fetch(); R[a]=u8(R[a]+R[b]); setfl(s8(R[a]))
    elif op==0x22: a=fetch(); b=fetch(); R[a]=u8(R[a]-R[b]); setfl(s8(R[a]))
    elif op==0x23: a=fetch(); b=fetch(); R[a]&=R[b]; setfl(R[a])
    elif op==0x24: a=fetch(); b=fetch(); R[a]^=R[b]; setfl(R[a])
    elif op==0x25: a=fetch(); b=fetch(); R[a]=R[b]
    elif op==0x30: hi=fetch(); lo=fetch(); PC=(hi<<8)|lo
    elif op==0x31:
        hi=fetch(); lo=fetch()
        if FL&1: PC=(hi<<8)|lo
    elif op==0x32:
        hi=fetch(); lo=fetch()
        if not (FL&1): PC=(hi<<8)|lo
    elif op==0x40:
        hi=fetch(); lo=fetch(); sp=MEM.get(0xFE,0xFF)
        MEM[sp]=PC&0xFF; MEM[sp-1]=PC>>8; MEM[0xFE]=sp-2; PC=(hi<<8)|lo
    elif op==0x41:
        sp=MEM.get(0xFE,0xFF); PC=(MEM[sp+2]<<8)|MEM[sp+3]; MEM[0xFE]=sp+2
    elif op==0x50: a=fetch(); R[a]=random.randint(0,255); setfl(R[a])
    elif op==0x60:
        n=datetime.datetime.now(); R[0],R[1],R[2]=n.hour,n.minute,n.second
    elif op==0x70: a=fetch(); b=fetch(); setfl(s8(R[a]-R[b]))
    elif op==0x80:
        a=fetch(); hi=fetch(); lo=fetch(); R[a]=MEM[(hi<<8)|lo]
    elif op==0x81:
        hi=fetch(); lo=fetch(); a=fetch(); MEM[(hi<<8)|lo]=R[a]
    elif op==0xFF: syscall(fetch())
    else:
        OUT.append(f"[unknown opcode {op:02X}]")

def run(path):
    global prog,PC,HALTED,MEM
    # 启动前检查文件
    if not os.path.exists(path):
        error_log("0x0001", f"program file not found: {path}")
        return
    try:
        data=open(path).read()
        prog=[int(x,16) for x in data.split() if len(x)==2 and all(c in "0123456789ABCDEFabcdef" for c in x)]
    except Exception as e:
        error_log("0x0002", f"hex decode failed: {e}")
        return
    if not prog:
        error_log("0x0003", "empty program (no hex bytes)")
        return
    if prog[0] not in (0xFF,0x00,0x01,0x10,0xE5):
        error_log("0x0004", f"invalid entry opcode 0x{prog[0]:02X}")
        return
    MEM={}; MEM[0xFE]=0xFF; R[:]=[0]*16; PC=0; HALTED=False
    steps=0
    try:
        while not HALTED and steps<100000:
            step(); steps+=1
            if OUT:
                sys.stdout.write("".join(OUT)); OUT.clear(); sys.stdout.flush()
    except Exception as e:
        error_log("0x0005", f"runtime exception: {type(e).__name__}: {e}")
        return
    if OUT: sys.stdout.write("".join(OUT)); OUT.clear()
    sys.stdout.write(f"[HALT] normal termination after {steps} steps\n")

if __name__=="__main__":
    if len(sys.argv)<2:
        error_log("0x0000", "no program specified (usage: vm.py program.hex)")
        sys.exit(1)
    run(sys.argv[1])
