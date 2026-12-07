#!/usr/bin/env python3
"""把 moonxlsx 生成的 hex dump 还原成 .xlsx 文件。

与 verify.py 的区别：
- verify.py   —— 校验固定的 demo 数据（19 项断言），是权威验证
- hex2xlsx.py —— 只做还原 + 基本结构检查，适合自定义数据

## 用法

```bash
moon run cmd/try > dump.txt
python scripts/hex2xlsx.py dump.txt mytest.xlsx
```

## 依赖

```bash
pip install openpyxl   # 可选，不装则只做 ZIP 结构检查
```
"""

import sys
import zipfile
from pathlib import Path


def parse_dump(dump_path: Path) -> bytes:
    """从 hex dump 文本还原二进制数据。

    标记行（HEXDUMP_BEGIN / HEXDUMP_END）之间的内容是十六进制字节，
    标记外的内容（摘要信息）会被忽略。
    """
    lines = dump_path.read_text(encoding="utf-8").splitlines()
    try:
        start = lines.index("HEXDUMP_BEGIN") + 1
        end = lines.index("HEXDUMP_END")
    except ValueError:
        raise SystemExit(
            "dump 文件缺少 HEXDUMP_BEGIN / HEXDUMP_END 标记\n"
            "请确认用的是 `moon run cmd/try > dump.txt`"
        )
    hex_lines = [ln.strip() for ln in lines[start:end] if ln.strip()]
    bad = [ln for ln in hex_lines if len(ln) != 2]
    if bad:
        raise SystemExit(f"存在非两位十六进制行：{bad[:5]}")
    return bytes(int(ln, 16) for ln in hex_lines)


def main() -> None:
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)

    dump_path = Path(sys.argv[1])
    out_path = Path(sys.argv[2])

    data = parse_dump(dump_path)
    out_path.write_bytes(data)
    print(f"[1/3] 已还原 {len(data)} 字节 -> {out_path}")

    # ---- ZIP 结构检查 ----
    with zipfile.ZipFile(out_path) as zf:
        bad = zf.testzip()
        if bad is not None:
            raise SystemExit(f"ZIP 校验失败，损坏条目：{bad}")
        names = zf.namelist()
        print(f"[2/3] ZIP 结构合法，共 {len(names)} 个条目")

        required = {
            "[Content_Types].xml",
            "_rels/.rels",
            "xl/workbook.xml",
            "xl/_rels/workbook.xml.rels",
        }
        missing = required - set(names)
        if missing:
            raise SystemExit(f"缺少必需部件：{missing}")

    # ---- openpyxl 读取（可选）----
    try:
        from openpyxl import load_workbook
    except ImportError:
        print("[3/3] 未安装 openpyxl，跳过解析检查（pip install openpyxl）")
        print(f"\n现在可以用 Excel / WPS 打开 {out_path} 查看内容。")
        return

    wb = load_workbook(out_path)
    print(f"[3/3] openpyxl 成功打开，工作表：{wb.sheetnames}")
    for name in wb.sheetnames:
        ws = wb[name]
        print(f"\n--- 「{name}」{ws.max_row} 行 × {ws.max_column} 列 ---")
        for row in ws.iter_rows(values_only=True):
            cells = ["" if v is None else repr(v) for v in row]
            print("  " + " | ".join(cells))

    print(f"\n现在可以用 Excel / WPS 打开 {out_path} 查看实际显示效果。")


if __name__ == "__main__":
    main()
