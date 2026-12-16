"""Run the opt-in iOS Files picker test with generated statements on a named simulator."""
import argparse
import os
import subprocess
import tempfile
import zipfile
from pathlib import Path
from xml.sax.saxutils import escape

HEADER = ["交易时间", "交易对方", "收/支", "交易状态", "交易订单号", "金额"]
PAYMENT = ["2026-12-01 08:30:00", "小满花店", "支出", "交易成功", "0000123456789012345678", "18.50"]


def write_workbook(path):
    # Keep the order number as text to preserve its leading zeros and full precision.
    def row(number, values):
        cells = "".join(f'<c t="inlineStr"><is><t>{escape(v)}</t></is></c>' for v in values)
        return f'<row r="{number}">{cells}</row>'

    schema = "http://schemas.openxmlformats.org"
    sheet = f"{schema}/spreadsheetml/2006/main"
    rel = f"{schema}/officeDocument/2006/relationships"
    mime = "application/vnd.openxmlformats-officedocument.spreadsheetml"
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as archive:
        archive.writestr("[Content_Types].xml", f'''<Types xmlns="{schema}/package/2006/content-types">
            <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
            <Override PartName="/xl/workbook.xml" ContentType="{mime}.sheet.main+xml"/>
            <Override PartName="/xl/worksheets/sheet1.xml" ContentType="{mime}.worksheet+xml"/></Types>''')
        for name, kind, target in [("_rels/.rels", "officeDocument", "xl/workbook.xml"),
                                   ("xl/_rels/workbook.xml.rels", "worksheet", "worksheets/sheet1.xml")]:
            archive.writestr(name, f'''<Relationships xmlns="{schema}/package/2006/relationships">
                <Relationship Id="rId1" Type="{rel}/{kind}" Target="{target}"/></Relationships>''')
        archive.writestr("xl/workbook.xml", f'''<workbook xmlns="{sheet}" xmlns:r="{rel}">
            <sheets><sheet name="Alipay" sheetId="1" r:id="rId1"/></sheets></workbook>''')
        archive.writestr("xl/worksheets/sheet1.xml", f'''<worksheet xmlns="{sheet}">
            <sheetData>{row(1, HEADER)}{row(2, PAYMENT)}</sheetData></worksheet>''')


def generate(folder):
    suffix = folder.name[len("NumiQA-"):]
    csv = ",".join(HEADER) + "\r\n" + ",".join(PAYMENT) + "\r\n"
    (folder / f"NumiEmpty-{suffix}.csv").write_text("type,amount\n", encoding="utf-8")
    (folder / f"NumiAlipay-{suffix}.csv").write_bytes(csv.encode("gb18030"))
    (folder / f"NumiWeChat-{suffix}.csv").write_bytes(csv.replace("交易订单号", "交易单号").encode("utf-16"))
    write_workbook(folder / f"NumiRepeat-{suffix}.xlsx")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("udid", help="iOS simulator UDID")
    parser.add_argument("--derived-data", default="build/StatementPicker")
    parser.add_argument("--reuse-build", action="store_true")
    args = parser.parse_args()
    subprocess.run(["xcrun", "simctl", "bootstatus", args.udid, "-b"], check=True)
    groups = subprocess.check_output(["xcrun", "simctl", "get_app_container", args.udid,
                                      "com.apple.DocumentsApp", "groups"], text=True)
    containers = dict(line.split("\t", 1) for line in groups.splitlines() if "\t" in line)
    root = Path(containers["group.com.apple.FileProvider.LocalStorage"]) / "File Provider Storage"
    with tempfile.TemporaryDirectory(prefix="NumiQA-", dir=root) as directory:
        folder = Path(directory)
        generate(folder)
        subprocess.run([
            "xcodebuild", "-project", "Numi.xcodeproj", "-scheme", "Numi",
            "-destination", f"platform=iOS Simulator,id={args.udid}",
            "-derivedDataPath", args.derived_data, "-parallel-testing-enabled", "NO",
            "test-without-building" if args.reuse_build else "test",
            "-only-testing:NumiUITests/NumiUITests/testStatementSystemPicker",
        ], check=True, env={**os.environ, "TEST_RUNNER_NUMI_PICKER_FIXTURES": folder.name})


if __name__ == "__main__":
    main()
