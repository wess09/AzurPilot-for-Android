"""Test conflict handling without accessing a MirrorChyan account or artifact."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path
import unittest
from unittest.mock import Mock, patch

spec = spec_from_file_location("mirrorchyan_upload", Path(__file__).resolve().parents[1] / "mirrorchyan" / "upload.py")
upload = module_from_spec(spec)
spec.loader.exec_module(upload)


class VersionConflictTest(unittest.TestCase):
    data = {"name": "1.3.292", "os": "android", "arch": "arm64", "channel": "stable"}

    @patch.object(upload.requests, "get")
    @patch.object(upload.requests, "post")
    def test_exact_public_version_stops_before_transfer_without_exposing_token(self, post, get):
        post.return_value.status_code = 409
        get.return_value = Mock(status_code=200)
        get.return_value.json.return_value = {
            "code": 0,
            "data": {"version_name": "1.3.292", "os": "android", "arch": "arm64", "channel": "stable"},
        }
        with self.assertRaises(upload.PublishedVersionConflict):
            upload.upload("AzurPilotAndroid", "not-opened.apk", self.data, {"Authorization": "secret"}, "file.apk")
        post.assert_called_once()
        get.assert_called_once()
        self.assertNotIn("headers", get.call_args.kwargs)
        self.assertEqual(get.call_args.kwargs["params"]["arch"], "arm64")

    @patch.object(upload.requests, "get")
    @patch.object(upload.requests, "post")
    def test_other_platform_conflict_is_not_confirmed(self, post, get):
        post.return_value.status_code = 409
        get.return_value = Mock(status_code=200)
        get.return_value.json.return_value = {
            "code": 0,
            "data": {"version_name": "1.3.292", "os": "android", "arch": "x86_64", "channel": "stable"},
        }
        self.assertFalse(upload.upload("AzurPilotAndroid", "not-opened.apk", self.data, {}, "file.apk"))

    @patch.object(upload.requests, "get")
    def test_x86_64_request_matches_amd64_response(self, get):
        get.return_value = Mock(status_code=200)
        get.return_value.json.return_value = {
            "code": 0,
            "data": {"version_name": "1.3.292", "os": "android", "arch": "amd64", "channel": "stable"},
        }
        self.assertTrue(upload.is_public_version("AzurPilotAndroid", {**self.data, "arch": "x86_64"}))
        self.assertFalse(upload.is_public_version("AzurPilotAndroid", {**self.data, "arch": ""}))

    @patch.object(upload.requests, "get", side_effect=upload.requests.Timeout)
    @patch.object(upload.requests, "post")
    def test_timeout_in_public_check_keeps_original_failure_path(self, post, get):
        post.return_value.status_code = 409
        self.assertFalse(upload.upload("AzurPilotAndroid", "not-opened.apk", self.data, {}, "file.apk"))


if __name__ == "__main__":
    unittest.main()
