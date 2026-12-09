"""Albania, step 0: copy the sheets of the SII workbooks that the Stata steps read into csv files.

    python "00 - ALB - Convert workbooks to csv.py"

Why: the old-age workbook is 280 MB (573,878 rows, 149 columns), too large for Stata's import excel.
Nothing is changed, dropped or recoded here: the values are copied as they are (dates as yyyy-mm-dd),
so that every cleaning decision is in the Stata scripts.

Reads (never written to):  Albania\\Data\\2022\\*.xlsx
Writes:                    Albania\\Inputs\\RAW\\<name>.csv  and  Albania\\Outputs\\00_conversion_log.txt
"""
import csv
import datetime as dt
from pathlib import Path

import openpyxl

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "Data" / "2022"
RAW = ROOT / "Inputs" / "RAW"
OUT = ROOT / "Outputs"

# workbook, sheet, row of the column names (1-based), number of columns kept, output name
JOBS = [
    ("Old Age Beneficiaries.xlsx", "pleqeri", 2, 63, "old_age_beneficiaries"),
    ("DISABLED (1).xlsx", "disabled", 1, 16, "disability_beneficiaries"),
    ("SURVIVOR (1).xlsx", "survivor", 1, 17, "survivor_beneficiaries"),
    ("self employed in rural.xlsx", "Sheet2", 1, 9, "rural_self_employed"),
    ("Supplementary Scheme_Contributors_12.2022.xlsx", "Merged", 1, 18, "supplementary_contributors"),
]


def text(v):
    if v is None:
        return ""
    if isinstance(v, dt.datetime):
        return v.strftime("%Y-%m-%d")
    if isinstance(v, dt.date):
        return v.isoformat()
    if isinstance(v, float) and v == int(v):
        return str(int(v))
    return str(v).replace("﻿", "").strip()


def rows_from_file(book, sheet, ncol):
    """Rows of a sheet, read from the file."""
    wb = openpyxl.load_workbook(DATA / book, read_only=True, data_only=True)
    try:
        for row in wb[sheet].iter_rows(values_only=True, max_col=ncol):
            yield row
    finally:
        wb.close()


def rows_from_excel(book, sheet, ncol, block=20000):
    """Rows of a sheet of a workbook that is open in Excel (the file is then locked for other programs).
    Values are only read; nothing is changed in the workbook."""
    import win32com.client

    xl = win32com.client.GetActiveObject("Excel.Application")
    wb = next(b for b in xl.Workbooks if b.Name == book)
    ws = wb.Worksheets(sheet)
    last = ws.UsedRange.Row + ws.UsedRange.Rows.Count - 1
    for first in range(1, last + 1, block):
        end = min(first + block - 1, last)
        values = ws.Range(ws.Cells(first, 1), ws.Cells(end, ncol)).Value
        for row in values:
            yield row


def main():
    RAW.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    log = []
    for book, sheet, header_row, ncol, name in JOBS:
        try:
            with open(DATA / book, "rb"):
                pass
            source, how = rows_from_file(book, sheet, ncol), "file"
        except PermissionError:
            source, how = rows_from_excel(book, sheet, ncol), "open workbook in Excel"
        rows = 0
        with open(RAW / f"{name}.csv", "w", newline="", encoding="utf-8") as fh:
            w = csv.writer(fh)
            for i, row in enumerate(source, start=1):
                if i < header_row:
                    continue
                vals = [text(v) for v in row]
                vals += [""] * (ncol - len(vals))
                if i == header_row:
                    w.writerow(vals)
                    continue
                if not any(vals):
                    continue
                w.writerow(vals)
                rows += 1
        log.append(f"{book} | sheet {sheet} | {rows} data rows | {ncol} columns | read from the {how} -> Inputs/RAW/{name}.csv")
        print(log[-1], flush=True)
    (OUT / "00_conversion_log.txt").write_text("\n".join(log) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
