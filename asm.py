# -*- coding: utf-8 -*-
"""HEX-OS 汇编器：把助记符汇编成纯十六进制字节码。
用法: python3 asm.py src.asm program.hex
"""
import sys

OPS = {
 "HALT":0x00,"NOP":0x01,"PRINT":0x10,"IN":0x11,
 "MOV":0x20,"ADD":0x21,"SUB":0x22,"AND":0x23,"XOR":0x24,"MOVREG":0x25,
 "JMP":0x30,"JZ":0x31,"JNZ":0x32,"CALL":0x40,"RET":0x41,
 "RAND":0x50,"TIME":0x60,"CMP":0x70,"LOAD":0x80,"STORE":0x81,
 "SYS":0xFF,
}
SYSCALL = {"CLS":0xE0,"NL":0xE1,"DECR0":0xE2,"HEXR0":0xE3,"CHR":0xE4,"BOOT":0xE5,"EXIT":0xFF}

def assemble(src):
    lines=[l.strip() for l in open(src,encoding='utf-8')]
    # 第一遍: 标签
    labels={}; addr=0; code=[]
    for ln in lines:
        if not ln or ln.startswith(';'): continue
        if ln.endswith(':'):
            labels[ln[:-1]]=addr; continue
        code.append((ln,addr)); addr+=inst_len(ln)
    # 第二遍: 生成字节
    out=[]
    for ln,a in code:
        out += compile_inst(ln,labels,a)
    return out

def inst_len(ln):
    p=ln.split(None,1); m=p[0].upper(); arg=p[1] if len(p)>1 else ""
    if m=="PRINT": return 1+1+len(arg.strip('"').encode())
    if m=="IN":
        parts=arg.split(',')
        return 1+1+len(parts[0].strip().strip('"').encode())+1
    if m in ("MOV",): return 3
    if m in ("ADD","SUB","AND","XOR","CMP","MOVREG"): return 3
    if m in ("JMP","JZ","JNZ","CALL"): return 3
    if m in ("RET","HALT","NOP","RAND"): return 1 if m in ("RET","HALT","NOP") else 2
    if m=="RAND": return 2
    if m=="TIME": return 1
    if m=="SYS": return 2
    if m in ("LOAD","STORE"): return 4
    return 1

def compile_inst(ln,labels,addr):
    p=ln.split(None,1); m=p[0].upper(); arg=p[1].strip() if len(p)>1 else ""
    b=[OPS[m]]
    if m=="PRINT":
        s=arg.strip('"').encode(); b.append(len(s)); b+=list(s)
    elif m=="IN":
        # IN "提示", Rx
        parts=arg.split(','); s=parts[0].strip().strip('"').encode()
        rx=int(parts[1].strip()[1:]);
        b.append(len(s)); b+=list(s); b.append(rx)
    elif m=="MOV":
        x,y=[t.strip() for t in arg.split(',')]
        # 支持 MOV R1, 5  和  5, R1 两种写法
        if x.startswith('R') or x.startswith('r'):
            rx=int(x[1:]); val=int(y,0)
        else:
            val=int(x,0); rx=int(y[1:])
        b+=[rx, val&0xFF]
    elif m in ("ADD","SUB","AND","XOR","CMP","MOVREG"):
        a,c=[t.strip() for t in arg.split(',')]
        b+=[int(a[1:]),int(c[1:])]
    elif m in ("JMP","JZ","JNZ","CALL"):
        t=labels[arg]; b+=[t>>8, t&0xFF]
    elif m=="RAND":
        b+=[int(arg[1:])]
    elif m=="SYS":
        b+=[SYSCALL[arg.upper()]]
    elif m in ("LOAD","STORE"):
        if m=="LOAD":
            rx,ad=arg.split(','); ad=ad.strip('[]'); v=int(ad,0)
            b+=[int(rx[1:]), v>>8, v&0xFF]
        else:
            ad,rx=arg.split(','); ad=ad.strip('[]'); v=int(ad,0)
            b+=[v>>8, v&0xFF, int(rx[1:])]
    return b

def main():
    out=assemble(sys.argv[1])
    hexs=" ".join(f"{x:02X}" for x in out)
    open(sys.argv[2],'w').write(hexs+"\n")
    print(f"汇编完成: {len(out)} 字节 -> {sys.argv[2]}")
    # 每16字节换行显示
    for i in range(0,len(out),16):
        print(" ".join(f"{x:02X}" for x in out[i:i+16]))

if __name__=="__main__": main()
