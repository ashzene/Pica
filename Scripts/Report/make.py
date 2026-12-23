"""Bind unmodified offscreen captures and the corresponding measurements to one local report."""
import base64
import csv
import json
from pathlib import Path
import sys


root = Path(sys.argv[1])
target = Path(sys.argv[2])
source = (root / "source.txt").read_text().strip()
if source != "737ee0807da563d54aa1be822980b0db8ab1a3e8":
    raise SystemExit("This report documents the unmodified Toss Build 230 checkout.")


def encoded(data):
    return base64.b64encode(data).decode("ascii")


def table(name):
    return list(csv.DictReader((root / f"{name}.csv").read_text().splitlines()))


windows = table("Windows")
data = {"figures": {}, "csv": {}, "workHeight": int(float(windows[0]["Visible screen height pt"]))}
for name, label in [("Popovers", "弹窗"), ("Settings", "设置"), ("Windows", "窗口"), ("Layouts", "布局"), ("Insets", "分边测量")]:
    data["csv"][label] = {"name": "Toss230-" + name + ".csv", "src": encoded((root / f"{name}.csv").read_bytes())}
for kind, folder, name in [("menu", "extended", "Popovers"), ("settings", "settings", "Settings")]:
    samples = {record["Fixture"]: record for record in table(name)}
    for lang in ["en", "zh"]:
        for theme in ["light", "dark"]:
            for state in ["paired", "unpaired"]:
                key = f"{kind}-{lang}-{theme}-{state}"
                if kind == "menu":
                    code = "zh-Hans" if lang == "zh" else "en"
                    file = f"menu-{code}-{theme}-{int(state == 'paired')}-idle@2x.png"
                else:
                    file = f"{key}.png"
                content = (root / folder / file).read_bytes()
                data["figures"][key] = {"file": file, "src": "data:image/png;base64," + encoded(content),
                                        "data": samples[file]}
html = Path(__file__).with_name("Report.html").read_text().replace("__EVIDENCE__", json.dumps(data, separators=(",", ":")))
target.write_text(html.replace("__INITIAL_IMAGE__", data["figures"]["menu-en-light-paired"]["src"]))
print(f"{target} · {target.stat().st_size} bytes · {len(data['figures'])} native captures")
