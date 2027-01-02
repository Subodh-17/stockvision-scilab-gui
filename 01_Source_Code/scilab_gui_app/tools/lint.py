"""Checks the Scilab code without running it: python tools/lint.py

Reports functions that are never called, defined twice, called but not defined, results that are never set, values that are
set but never used, leftover TODO notes and errors that are caught but not looked at; in the program files also lines over
200 characters and files over 800 lines. Exits with 1 when it finds anything.
"""

import re
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROGRAM = sorted(p for p in ROOT.glob("*.sce") if not p.name.startswith(("test_", "run_", "generate_")))
OTHERS = sorted({*ROOT.glob("*.sce"), *(ROOT / "tools").glob("*.sce")} - set(PROGRAM))
OWN = re.compile(r"\b(?:sv|mda|ee)_\w+(?=\s*\()")  # the project's own functions
STRING = re.compile(r"""(?<![\w)\]}.'])'(?:[^'"]|''|""|"')*'|"(?:[^"']|""|''|'")*\"""")
NAME = r"[A-Za-z_]\w*"


def strip(line: str) -> str:
    """The line without its strings and its comment."""
    line = STRING.sub('""', line)
    return line.split("//")[0]


def functions(code: list[str]):
    """(line number, results, name, arguments, body) of every function."""
    start = None
    for i, line in enumerate(code):
        m = re.match(rf"\s*function\s+(?:\[?([^\]=]*)\]?\s*=\s*)?({NAME})\s*(?:\((.*?)\))?", line)
        if m:
            start, head = i, m
        if re.search(r"\bendfunction\b", line) and start is not None:
            body = code[start + 1 : i] if i > start else [line[head.end() :]]
            yield start + 1, re.findall(NAME, head[1] or ""), head[2], re.findall(NAME, head[3] or ""), body
            start = None


def main() -> int:
    found = []
    texts = {p: p.read_text(encoding="utf-8").splitlines() for p in [*PROGRAM, *OTHERS]}
    everything = "\n".join("\n".join(t) for t in texts.values())
    words = Counter(re.findall(r"\w+", everything))
    built = re.findall(r'"(\w+_)"', everything)  # names put together in a string, such as "ui_page_" + page
    defined = Counter()
    for path, lines in texts.items():
        where = path.relative_to(ROOT).as_posix()
        code = [strip(x) for x in lines]
        opened, closed = (len(re.findall(rf"\b{w}\b", "\n".join(code))) for w in ("function", "endfunction"))
        if opened != closed:
            found.append(f"{where}: {opened} function lines but {closed} endfunction lines")
        if path in PROGRAM and len(lines) > 800:
            found.append(f"{where}: {len(lines)} lines (at most 800)")
        for n, line in enumerate(lines, 1):
            if path in PROGRAM and len(line) > 200 and not re.search(r'"[^"]{90,}', line):  # a long message may stay on one line
                found.append(f"{where}:{n}: {len(line)} characters (at most 200)")
            if re.search(r"\b(TODO|FIXME|HACK)\b", line):
                found.append(f"{where}:{n}: leftover note")
            if re.match(r"\s*execstr\(.*errcatch", line):
                found.append(f"{where}:{n}: the error code of execstr is not looked at")
            after = code[n].strip() if n < len(code) else ""
            if path in PROGRAM and re.match(r"\s*catch\s*$", code[n - 1]) and after == "end":
                found.append(f"{where}:{n}: an error is caught and nothing is done with it")
        for n, results, name, args, body in functions(code):
            if path in PROGRAM:
                defined[name] += not lines[n - 1].startswith(" ")  # a function inside another one is its own affair
                if words[name] < 2 and not any(name.startswith(x) for x in built):
                    found.append(f"{where}:{n}: {name} is never called")
            text = re.sub(rf"([,(]\s*){NAME}\s*=(?!=)", r"\1", "\n".join(body))  # named arguments of a call are not variables
            if "execstr" in text:
                continue  # names may be used inside a string
            # Only "name = value": changing a part of something, such as the colour of a chart line, already uses it.
            sets = Counter(re.findall(rf"(?<![\w.])(?<!for )({NAME})\s*=(?!=)", text))
            for group in re.findall(r"\[([^\[\]=]*)\]\s*=(?!=)", text):
                sets.update(re.findall(NAME, group))
            shared = set(re.findall(NAME, " ".join(re.findall(r"^\s*global\s+(.*)$", text, re.MULTILINE))))
            uses = Counter(re.findall(rf"(?<![\w.])({NAME})", text))
            for r in results:
                if path in PROGRAM and r not in sets and r not in args:
                    found.append(f"{where}:{n}: {name} never sets its result {r}")
            for v, k in sets.items():
                multiple = re.search(
                    rf"\[[^\[\]=]*\b{v}\b[^\[\]=]*\]\s*=(?!=)", text
                )  # a result that has to be taken to reach the next one
                if uses[v] <= k and v not in shared and v not in results and v not in args and not multiple:
                    found.append(f"{where}:{n}: {name} sets {v} but never uses it")
    found += [f"{name} is defined {k} times" for name, k in defined.items() if k > 1]
    local = {m for t in texts.values() for m in re.findall(rf"\bfunction\s+(?:[^=\n]*=\s*)?({NAME})", "\n".join(t))}
    found += [f"{name} is called but not defined" for name in sorted(set(OWN.findall(everything)) - local)]
    print("\n".join(found) or f"{len(texts)} files, {sum(defined.values())} functions: nothing found")
    return bool(found)


if __name__ == "__main__":
    sys.exit(main())
