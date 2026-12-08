"""准备唯一推理引擎的固定版本源码，不拉取厂商执行库。

Prepares the pinned sole inference engine without vendor execution libraries.
"""
import hashlib
import json
import shutil
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
COMMIT = '024a946b0b8fcf87c8a418229fadd4cd7858ffba'
SHA256 = 'b198889b75fde9c8231e472ea3e1228f773bc2e32ab8b2f5287a3105beb934ce'

def main():
    """校验来源后解压到独立目录，已有正确版本不重复写入。 / Verifies and extracts the pinned source once."""
    output = ROOT / 'tools/.cache/mnn-runtime'
    output.mkdir(parents=True, exist_ok=True)
    archive = output / 'source.zip'
    if not archive.is_file():
        cached = ROOT / 'tools/.cache/ocr-runtime/downloads/mnn-source.zip'
        if cached.is_file():
            shutil.copyfile(cached, archive)
        else:
            temporary = archive.with_suffix('.partial')
            with urllib.request.urlopen(f'https://codeload.github.com/alibaba/MNN/zip/{COMMIT}', timeout=60) as src, temporary.open('wb') as dst:
                shutil.copyfileobj(src, dst)
            temporary.replace(archive)
    with archive.open('rb') as stream:
        assert hashlib.file_digest(stream, 'sha256').hexdigest() == SHA256, 'MNN source checksum mismatch'
    source = output / 'source'
    marker = source / '.source-version'
    if marker.is_file() and marker.read_text() == COMMIT:
        return
    assert not source.exists(), 'Remove the incomplete MNN source directory before retrying'
    source.mkdir()
    with zipfile.ZipFile(archive) as package:
        prefix = f'MNN-{COMMIT}/'
        for item in package.infolist():
            if item.is_dir() or not item.filename.startswith(prefix):
                continue
            target = source / item.filename[len(prefix):]
            assert target.resolve().is_relative_to(source.resolve())
            target.parent.mkdir(parents=True, exist_ok=True)
            with package.open(item) as src, target.open('wb') as dst:
                shutil.copyfileobj(src, dst)
    marker.write_text(COMMIT)
    (output / 'provenance.json').write_text(json.dumps({'commit': COMMIT, 'sha256': SHA256}, indent=2) + '\n')
    print(f'MNN ready: {COMMIT}')

if __name__ == '__main__':
    main()
