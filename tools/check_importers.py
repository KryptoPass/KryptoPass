"""Every importer has its illustrated tutorial: see docs/guia-importadores.md."""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
IMPORTERS = ROOT.parent / "kryptopass-core/crates/kp-import/src/importers"
DOC = ROOT / "doc"
SYMBOL = re.compile("[\u2190-\u21ff\u2300-\u23ff\u25a0-\u27bf\u2900-\u2bff\u2630\U0001f300-\U0001faff]")
ALLOWED_MAIL = re.compile(r"@(?:[\w-]+\.)*example\.(?:org|com|net)$")


def field(source, name):
    found = re.search(rf'\b{name}:\s*"([^"]+)"', source)
    return found and found[1]


def check_tutorial(name, source, chapter, sections, problems):
    def problem(rule, text):
        problems.append(f"{name}: {text} ({rule})")

    section = field(source, "handbook_section")
    url = field(source, "official_url")
    if not section or not url:
        problem("L4", "ExportGuide sin handbook_section u official_url literales")
        return
    if section not in sections:
        problem("T1", f"falta <sect1 id=\"{section}\"> en el capítulo «import»")
        return
    if section == next(iter(sections)):
        problem("T1", "su sección es la primera del capítulo y no tiene página propia")
    body = sections[section]
    if SYMBOL.search(source) or SYMBOL.search(body):
        problem("L11", "usa un símbolo Unicode como icono")
    if f'linkend="{section}"' not in sections.get("import-steps", ""):
        problem("T2", "no está en la lista de gestores de «import-steps»")
    if url not in body:
        problem("T3", "no enlaza a la ayuda oficial")
    if "<important>" not in body:
        problem("T8", "no avisa de borrar el archivo exportado")

    images = re.findall(r'<mediaobject>.*?</mediaobject>', body, re.S)
    if not images:
        problem("T9", "no tiene ilustraciones")
    numbers = []
    for image in images:
        file = re.search(r'fileref="([^"]+)"', image)[1]
        if "<textobject>" not in image:
            problem("T9", f"{file} no tiene texto alternativo")
        if not (DOC / file).is_file():
            problem("I11", f"falta doc/{file}")
        page = DOC / "illustrations" / Path(file).with_suffix(".html").name
        if not page.is_file():
            problem("I11", f"falta {page.relative_to(ROOT)}")
            continue
        html = page.read_text(encoding="utf-8")
        numbers += sorted(int(n) for n in re.findall(r'<call-out n="(\d+)"', html))
        for mail in set(re.findall(r"[\w.+-]+@[\w.-]+\w", html)):
            if not ALLOWED_MAIL.search(mail):
                problem("I9", f"{page.name} tiene un correo que no es de example.org")
    steps = len(re.findall(r"<step>", body))
    if images and numbers != list(range(1, len(numbers) + 1)):
        problem("I5", f"los números no van seguidos desde 1: {numbers}")
    if not numbers or len(numbers) > steps:
        problem("I5", f"{len(numbers)} números para {steps} pasos")


def main():
    if not IMPORTERS.is_dir():
        sys.exit(f"No se encuentra {IMPORTERS}")
    book = (DOC / "index.docbook").read_text(encoding="utf-8")
    book = re.sub(r"<!--.*?-->", "", book, flags=re.S)
    chapter = re.search(r'<chapter id="import">.*?</chapter>', book, re.S)
    if not chapter:
        sys.exit("El manual no tiene el capítulo «import»")
    sections = dict(re.findall(r'<sect1 id="([^"]+)">(.*?)</sect1>', chapter[0], re.S))
    problems = []
    importers = 0
    for entry in sorted(IMPORTERS.iterdir()):
        if entry.name == "mod.rs":
            continue
        files = sorted(entry.rglob("*.rs")) if entry.is_dir() else [entry]
        source = "\n".join(file.read_text(encoding="utf-8") for file in files)
        importers += 1
        check_tutorial(entry.stem, source, chapter[0], sections, problems)
    if problems:
        sys.exit("\n".join(problems) + "\nReglas: docs/guia-importadores.md")
    print(f"{importers} importadores con su tutorial.")


if __name__ == "__main__":
    main()
