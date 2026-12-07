#!/usr/bin/env python3
"""端到端验证：把 moonxlsx 生成的字节流还原成 .xlsx 并用 openpyxl 读取。

## 用法

```bash
cd moonxlsx
moon run cmd/dump > /tmp/dump.txt
python scripts/verify.py /tmp/dump.txt out.xlsx
```

## 为什么需要这个脚本

MoonBit 核心库（`moonbitlang/core`）不含文件系统 API，而本库刻意保持
零依赖，所以库只负责生成字节流。落盘与「用真实 Excel 解析器打开」这一步
交给外部工具完成 —— 这也是最严格的验证方式：如果 openpyxl 能读出
正确的单元格值，说明生成的文件是合法的 xlsx。

## 依赖

```bash
pip install openpyxl
```
"""

import sys
import zipfile
from pathlib import Path


def parse_dump(dump_path: Path) -> bytes:
    """从 hex dump 文本还原二进制数据。"""
    lines = dump_path.read_text(encoding="utf-8").splitlines()
    try:
        start = lines.index("HEXDUMP_BEGIN") + 1
        end = lines.index("HEXDUMP_END")
    except ValueError:
        raise SystemExit("dump 文件缺少 HEXDUMP_BEGIN / HEXDUMP_END 标记")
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
    print(f"[1/4] 已还原 {len(data)} 字节 -> {out_path}")

    # ---- 校验 ZIP 结构 ----
    with zipfile.ZipFile(out_path) as zf:
        bad = zf.testzip()
        if bad is not None:
            raise SystemExit(f"ZIP 校验失败，损坏条目：{bad}")
        names = zf.namelist()
        print(f"[2/4] ZIP 结构合法，共 {len(names)} 个条目：")
        for n in names:
            print(f"        - {n}")

        required = {
            "[Content_Types].xml",
            "_rels/.rels",
            "xl/workbook.xml",
            "xl/_rels/workbook.xml.rels",
        }
        missing = required - set(names)
        if missing:
            raise SystemExit(f"缺少必需部件：{missing}")
        print("[2/4] 必需部件齐全")

    # ---- 用 openpyxl 读取（最严格的验证）----
    try:
        from openpyxl import load_workbook
    except ImportError:
        print("[3/4] 未安装 openpyxl，跳过解析验证（pip install openpyxl）")
        return

    wb = load_workbook(out_path)
    print(f"[3/4] openpyxl 成功打开，工作表：{wb.sheetnames}")

    expected_sheets = ["成绩表", "备注"]
    if wb.sheetnames != expected_sheets:
        raise SystemExit(f"工作表名不符：期望 {expected_sheets}，实际 {wb.sheetnames}")

    ws = wb["成绩表"]
    checks = [
        ("A1", "姓名"), ("B1", "科目"), ("C1", "分数"), ("D1", "及格"),
        ("A2", "张三"), ("C2", 95), ("D2", True),
        ("A3", "李四"), ("C3", 58.5), ("D3", False),
        ("A4", "王五"), ("C4", 72), ("D4", True),
        ("A5", "赵六"),
    ]
    failures = []
    for ref, want in checks:
        got = ws[ref].value
        ok = got == want
        mark = "OK" if ok else "FAIL"
        print(f"        {mark}  {ref}: 期望 {want!r}，实际 {got!r}")
        if not ok:
            failures.append((ref, want, got))

    # 空单元格
    for ref in ("C5", "D5"):
        got = ws[ref].value
        ok = got is None
        print(f"        {'OK' if ok else 'FAIL'}  {ref}: 期望 None，实际 {got!r}")
        if not ok:
            failures.append((ref, None, got))

    # 第二张表：转义与数值
    ws2 = wb["备注"]
    esc = ws2["B2"].value
    want_esc = "含特殊字符：<tag> & \"引号\" '单引号'"
    ok = esc == want_esc
    print(f"        {'OK' if ok else 'FAIL'}  B2 转义还原：{esc!r}")
    if not ok:
        failures.append(("B2", want_esc, esc))

    for ref, want in (("B4", -3.14), ("B5", 1234567890)):
        got = ws2[ref].value
        ok = got == want
        print(f"        {'OK' if ok else 'FAIL'}  {ref}: 期望 {want!r}，实际 {got!r}")
        if not ok:
            failures.append((ref, want, got))

    if failures:
        raise SystemExit(f"[4/4] 验证失败 {len(failures)} 项：{failures}")
    print("[4/4] 全部验证通过 —— 生成的文件是合法的 xlsx")


if __name__ == "__main__":
    main()
