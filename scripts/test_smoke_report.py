import io
import json
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path

from lib.smoke_report import RouteResult, write_report


class SmokeReportTest(unittest.TestCase):
    def test_summary_and_export_agree(self):
        results = [RouteResult("health", "GET", "/", 500, "fail", "请求失败"),
                   RouteResult("optional", "GET", "/optional", 0, "skipped", "未配置")]
        with tempfile.TemporaryDirectory() as folder, redirect_stdout(io.StringIO()) as output:
            path = Path(folder) / "report.json"
            self.assertEqual(write_report("local", results, str(path)), 1)
            report = json.loads(path.read_text())
            summary = json.loads(output.getvalue())
            self.assertEqual(summary["counts"], report["counts"])
            self.assertEqual(summary["skipped"][0]["reason"], "未配置")
            self.assertEqual(report["results"][0]["note"], "请求失败")

    def test_expected_rejection_is_not_a_failure(self):
        with redirect_stdout(io.StringIO()):
            result = RouteResult("auth", "GET", "/", 401, "expected_rejection")
            self.assertEqual(write_report("local", [result]), 0)
