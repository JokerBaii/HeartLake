"""API 冒烟测试的终端摘要和 JSON 报告。"""
import json
from dataclasses import asdict, dataclass
from pathlib import Path


@dataclass
class RouteResult:
    name: str
    method: str
    path: str
    status: int
    kind: str
    note: str = ""


def write_report(base_url: str, results: list[RouteResult], report_path: str = "") -> int:
    counts = {"pass": 0, "expected_rejection": 0, "fail": 0, "skipped": 0}
    failures, skipped = [], []
    for result in results:
        counts[result.kind] += 1
        if result.kind == "fail":
            failures.append(dict(name=result.name, method=result.method, path=result.path,
                                 status=result.status, note=result.note))
        elif result.kind == "skipped":
            skipped.append(dict(name=result.name, method=result.method, path=result.path,
                                reason=result.note))

    summary = {"base_url": base_url, "counts": counts}
    print(json.dumps({**summary, "failures": failures, "skipped": skipped},
                     ensure_ascii=False, indent=2))
    if report_path:
        report = {**summary, "results": [asdict(result) for result in results]}
        Path(report_path).write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    return int(bool(failures))
