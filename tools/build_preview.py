"""Build the runtime bundle from canonical addon manifests.

Only TOC-listed runtime sources, the AutoGear icon and the MIT LICENSE of each
addon enter the archive. Both AutoGear and LibForeverGear must be checked out
as sibling directories of this repository's parent (the addon collection root).
The game install is never touched; close WoW before manually installing both
addons.
"""
from pathlib import Path, PurePosixPath
import hashlib
import re
import zipfile
import argparse
import tempfile

ROOT = Path(__file__).resolve().parents[2]


def payload(addon):
    base = ROOT/addon
    toc = base/f"{addon}.toc"
    files = [toc.name]
    version = None
    for raw in toc.read_text(encoding="utf-8-sig").splitlines():
        line = raw.strip()
        if line.startswith("## Version:"):
            version = line.split(":",1)[1].strip()
        elif line and not line.startswith("#"):
            files.append(line.replace("\\","/"))
    if not version or not re.fullmatch(r"\d+\.\d+\.\d+",version):
        raise ValueError(f"invalid {addon} version")
    if addon=="AutoGear":
        flavor=base/"AutoGear_Camelot.toc"
        if flavor.read_bytes()!=toc.read_bytes(): raise ValueError("Camelot manifest differs from generic manifest")
        files.extend([flavor.name,"Media/AutoGearIcon.tga"])
    entries={}
    for name in files:
        rel=PurePosixPath(name)
        if rel.is_absolute() or ".." in rel.parts or ":" in name or rel.suffix not in {".lua",".toc",".xml",".tga"}:
            raise ValueError(f"invalid manifest path {name}")
        path=base.joinpath(*rel.parts).resolve(strict=True)
        if not path.is_relative_to(base.resolve()) or not path.is_file(): raise ValueError(f"redirected manifest path {name}")
        key=f"{addon}/{rel.as_posix()}"
        if key in entries: raise ValueError(f"duplicate manifest path {name}")
        entries[key]=path.read_bytes()
    license_path=(base/"LICENSE").resolve(strict=True)
    if not license_path.is_relative_to(base.resolve()) or not license_path.is_file():
        raise ValueError(f"invalid {addon} LICENSE")
    entries[f"{addon}/LICENSE"]=license_path.read_bytes()
    return version,entries


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--replace", action="store_true", help="replace this exact version archive after verifying a new temporary archive")
    args=parser.parse_args()
    version, entries=payload("AutoGear")
    library_version,lib=payload("LibForeverGear")
    entries.update(lib)
    output=ROOT/"AutoGear"/"dist"/f"AutoGear-{version}-LibForeverGear-{library_version}.zip"
    output.parent.mkdir(exist_ok=True)
    if output.exists() and not args.replace:
        raise FileExistsError(output)
    with tempfile.TemporaryDirectory(dir=output.parent) as temporary:
        candidate=Path(temporary)/output.name
        with zipfile.ZipFile(candidate,"x",compression=zipfile.ZIP_DEFLATED,compresslevel=9) as bundle:
            for name,data in sorted(entries.items()):
                info=zipfile.ZipInfo(name,(1980,1,1,0,0,0)); info.compress_type=zipfile.ZIP_DEFLATED
                bundle.writestr(info,data)
        with zipfile.ZipFile(candidate) as bundle:
            if bundle.testzip() or set(bundle.namelist())!=set(entries): raise ValueError("archive verification failed")
            for name,data in entries.items():
                if bundle.read(name)!=data: raise ValueError(f"archive payload mismatch: {name}")
        candidate.replace(output)
    print(f"Verified preview: {output} ({len(entries)} runtime files, {output.stat().st_size} bytes, SHA256 {hashlib.sha256(output.read_bytes()).hexdigest()})")
if __name__=="__main__": main()
