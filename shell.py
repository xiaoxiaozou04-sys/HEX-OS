# -*- coding: utf-8 -*-
"""HEX-OS Shell — UNIX 风格命令解释器。
启动后可用 ls / cat / echo / date / whoami / clear / help 等命令交互。
用法: python3 shell.py
"""
import os, sys, time, datetime, shutil

VERSION = "HexOS 1.1 (shell)"
HOSTNAME = "hexos"
USER = "root"
PROMPT = f"\033[1;36m{USER}@{HOSTNAME}\033[0m:\033[1;34m~{{}}\033[0m$ "
COL = {"red":"\033[31m","green":"\033[32m","yellow":"\033[33m",
       "blue":"\033[34m","cyan":"\033[36m","gray":"\033[90m","bold":"\033[1m","rst":"\033[0m"}

# ============ 虚拟文件系统 ============
FS = {"/": {"type": "dir", "children": {}}}
CWD = "/"
HISTORY = []
BOOT_TIME = time.time()

def ts():
    n = datetime.datetime.now()
    return f"{n.year:04d}年{n.month:02d}月{n.day:02d}日 {n.hour:02d}-{n.minute:02d}-{n.second:02d}"

def boot_log():
    print("Hello CodeWorld")
    print("HexOS Copyright (c) 2026 DSH. All rights reserved.")
    print(f"[INIT] boot sequence started at {ts()}")
    items = [
        ("virtual filesystem /", 0x01),
        ("shell command parser", 0x02),
        ("UNIX command set", 0x03),
        ("command history", 0x04),
        ("real-time clock", 0x05),
    ]
    for name, code in items:
        time.sleep(0.02)
        print(f"[OK] {name} initialized -> 0x{code:02X} at {ts()}")
    print(f"[INIT] shell ready at {ts()}\n")

def error_log(code, reason):
    print(f"{COL['red']}[ERROR] Code: {code}, err: {reason}  @ {ts()}{COL['rst']}")

# ============ 路径解析 ============
def resolve(path):
    """把路径解析成规范绝对路径"""
    if not path: return CWD
    parts = path.split("/")
    stack = []
    base = parts if path.startswith("/") else (CWD.split("/") + parts)
    for p in base:
        if p in ("", "."): continue
        elif p == "..":
            if stack: stack.pop()
        else: stack.append(p)
    return "/" + "/".join(stack) if stack else "/"

def get_node(path):
    path = resolve(path)
    if path == "/": return FS["/"]
    parts = [p for p in path.split("/") if p]
    node = FS["/"]
    for p in parts:
        node = node.get("children", {}).get(p)
        if node is None: return None
    return node

def parent(path):
    path = resolve(path)
    if path == "/": return FS["/"]
    parts = [p for p in path.split("/") if p]
    node = FS["/"]
    for p in parts[:-1]:
        node = node["children"].get(p)
        if node is None: return None
    return node

# ============ 命令实现 ============
def cmd_echo(args):
    print(" ".join(args))

def cmd_date(args):
    print(ts())

def cmd_whoami(args):
    print(USER)

def cmd_hostname(args):
    print(HOSTNAME)

def cmd_uname(args):
    print("HexOS")
    print("1.1")
    print("aarch64")
    print("DSH")

def cmd_uptime(args):
    s = int(time.time() - BOOT_TIME)
    print(f"up {s//60} min {s%60} sec")

def cmd_clear(args):
    sys.stdout.write("\033[2J\033[H"); sys.stdout.flush()

def cmd_pwd(args):
    print(CWD)

def cmd_ls(args):
    path = args[0] if args else CWD
    node = get_node(path)
    if node is None: error_log("0xE404", f"no such file or directory: {path}"); return
    if node["type"] != "dir": print(path); return
    kids = node.get("children", {})
    if not kids: return
    names = sorted(kids.keys())
    for n in names:
        if kids[n]["type"] == "dir":
            print(f"{COL['blue']}{n}/{COL['rst']}")
        else:
            print(n)

def cmd_cat(args):
    if not args: error_log("0xE401", "cat: missing operand"); return
    node = get_node(args[0])
    if node is None: error_log("0xE404", f"no such file: {args[0]}"); return
    if node["type"] != "file": error_log("0xE405", f"{args[0]}: is a directory"); return
    print(node.get("content", ""), end="" if node.get("content","").endswith("\n") else "\n")

def cmd_touch(args):
    if not args: error_log("0xE401", "touch: missing operand"); return
    for a in args:
        p = resolve(a); name = p.rstrip("/").split("/")[-1]
        par = parent(p)
        if par is None: error_log("0xE404", f"no such directory: {a}"); continue
        if par.get("type") != "dir": error_log("0xE405", f"not a directory: {a}"); continue
        if name not in par["children"]:
            par["children"][name] = {"type": "file", "content": ""}

def cmd_mkdir(args):
    if not args: error_log("0xE401", "mkdir: missing operand"); return
    for a in args:
        p = resolve(a); name = p.rstrip("/").split("/")[-1]
        par = parent(p)
        if par is None: error_log("0xE404", f"no such directory: {a}"); continue
        if name not in par["children"]:
            par["children"][name] = {"type": "dir", "children": {}}

def cmd_rm(args):
    if not args: error_log("0xE401", "rm: missing operand"); return
    for a in args:
        p = resolve(a); name = p.rstrip("/").split("/")[-1]
        par = parent(p)
        if par is None: error_log("0xE404", f"no such file: {a}"); continue
        node = par.get("children", {}).get(name)
        if node is None: error_log("0xE404", f"no such file: {a}"); continue
        if node["type"] == "dir" and node.get("children"): error_log("0xE403", f"{a}: directory not empty"); continue
        del par["children"][name]

def cmd_cd(args):
    global CWD
    if not args: CWD = "/"; return
    p = resolve(args[0]); node = get_node(p)
    if node is None: error_log("0xE404", f"no such directory: {args[0]}"); return
    if node["type"] != "dir": error_log("0xE405", f"{args[0]}: not a directory"); return
    CWD = p

def cmd_write(args):
    if not args: error_log("0xE401", "write: missing filename"); return
    p = resolve(args[0]); name = p.rstrip("/").split("/")[-1]
    par = parent(p)
    if par is None: error_log("0xE404", f"no such directory: {args[0]}"); return
    print("(输入内容，单独一行 END 结束)")
    lines = []
    while True:
        try: ln = input()
        except EOFError: break
        if ln == "END": break
        lines.append(ln)
    par["children"][name] = {"type": "file", "content": "\n".join(lines) + ("\n" if lines else "")}

def cmd_history(args):
    for i, h in enumerate(HISTORY, 1):
        print(f"{i:4d}  {h}")

def cmd_free(args):
    print("              total       used       free")
    print(f"Mem:          8.0G       1.2G       6.8G")
    print(f"Swap:         2.0G       0.0G       2.0G")

def cmd_version(args):
    print(VERSION)

def cmd_hex(args):
    """hex <十进制> 或 hex <0x十六进制>"""
    if not args:
        print("用法: hex 255  或  hex 0xFF"); return
    v = args[0]
    try:
        if v.lower().startswith("0x"): n = int(v, 16); print(f"DEC {n} = HEX {n:02X}")
        else: n = int(v); print(f"DEC {n} = HEX {n:04X} = BIN {n:016b}")
    except: error_log("0xE402", f"invalid number: {v}")

def cmd_help(args):
    helps = [
        ("ls [dir]", "列出目录内容"),
        ("cat <file>", "查看文件"),
        ("touch <file>", "新建文件"),
        ("write <file>", "写入文件(END结束)"),
        ("mkdir <dir>", "新建目录"),
        ("rm <file>", "删除文件"),
        ("cd [dir]", "切换目录"),
        ("pwd", "显示当前路径"),
        ("echo <text>", "打印文本"),
        ("date", "显示日期时间"),
        ("whoami", "当前用户"),
        ("hostname", "主机名"),
        ("uname", "系统信息"),
        ("uptime", "运行时长"),
        ("free", "内存占用"),
        ("hex <n>", "十进制/十六进制转换"),
        ("history", "命令历史"),
        ("clear", "清屏"),
        ("version", "版本号"),
        ("exit", "退出"),
    ]
    print(f"{COL['bold']}HEX-OS Shell 命令集{COL['rst']}")
    for c, d in helps:
        print(f"  {COL['cyan']}{c:<14}{COL['rst']} {d}")

COMMANDS = {
    "echo": cmd_echo, "date": cmd_date, "whoami": cmd_whoami, "hostname": cmd_hostname,
    "uname": cmd_uname, "uptime": cmd_uptime, "clear": cmd_clear, "pwd": cmd_pwd,
    "ls": cmd_ls, "cat": cmd_cat, "touch": cmd_touch, "mkdir": cmd_mkdir,
    "rm": cmd_rm, "cd": cmd_cd, "write": cmd_write, "history": cmd_history,
    "free": cmd_free, "version": cmd_version, "hex": cmd_hex, "help": cmd_help,
}

def repl():
    boot_log()
    print(f"输入 {COL['cyan']}help{COL['rst']} 查看命令。输入 {COL['cyan']}exit{COL['rst']} 退出。\n")
    while True:
        try:
            line = input(PROMPT.format(CWD if CWD != "/" else ""))
        except (EOFError, KeyboardInterrupt):
            print("\nbye."); break
        line = line.strip()
        if not line: continue
        HISTORY.append(line)
        parts = line.split()
        cmd = parts[0].lower(); args = parts[1:]
        if cmd == "exit": print("bye."); break
        if cmd == "reboot":
            print(f"{COL['yellow']}[INIT] rebooting...{COL['rst']}"); boot_log(); continue
        if cmd in COMMANDS:
            try: COMMANDS[cmd](args)
            except Exception as e:
                error_log("0xE500", f"{cmd}: {type(e).__name__}: {e}")
        else:
            print(f"{COL['red']}{cmd}: command not found{COL['rst']}  (输入 help)")

if __name__ == "__main__":
    repl()
