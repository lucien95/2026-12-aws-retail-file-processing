"""Reproducibly package the Lambda source without a network or external dependency."""
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_STORED

ROOT = Path(__file__).resolve().parents[1]
def package(destination):
    info = ZipInfo("handler.py", date_time=(1980, 1, 1, 0, 0, 0))
    info.external_attr = 0o644 << 16
    with ZipFile(destination, "w", compression=ZIP_STORED) as archive:
        archive.writestr(info, (ROOT / "app/handler.py").read_bytes())

if __name__ == "__main__":
    package(ROOT / "app/lambda.zip")
