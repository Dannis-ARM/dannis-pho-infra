#!/usr/bin/env python3
"""Verify an OSS AccessKey against the expected RAM policy for Pho.

Credentials are read from environment variables or a .env file and are
never printed. The script only creates a few small test objects under
<OSS_PREFIX>/_access_test/; it cannot delete them (deletion is expected to be
denied by the policy). The bucket owner can clean them up manually.

Required env vars:
  ALIBABA_CLOUD_ACCESS_KEY_ID
  ALIBABA_CLOUD_ACCESS_KEY_SECRET
  OSS_BUCKET
  OSS_REGION          (default: cn-hangzhou)
Optional:
  OSS_PREFIX          (default: photos) - use your own user prefix, e.g. photos/yuyang
  OSS_ENDPOINT        (default: https://oss-<region>.aliyuncs.com)
  OSS_ADDRESSING_STYLE  virtual (default) | path
  OSS_SIGNATURE_VERSION s3v4 (default) | s3
  OSS_SKIP_MULTIPART  1 to skip the 5 MiB multipart test

"""

from __future__ import annotations

import argparse
import os
import sys
import time
import uuid
from pathlib import Path
import boto3
from botocore.config import Config
from botocore.exceptions import BotoCoreError, ClientError


REQUIRED_ENV = (
    "ALIBABA_CLOUD_ACCESS_KEY_ID",
    "ALIBABA_CLOUD_ACCESS_KEY_SECRET",
    "OSS_BUCKET",
)


def load_dotenv() -> None:
    """Minimal .env loader (no external dependency); real env vars win."""
    candidates = [
        Path.cwd() / ".env",
        Path(__file__).resolve().parent.parent / ".env",
    ]
    for path in candidates:
        if not path.is_file():
            continue
        for raw in path.read_text(encoding="utf-8").splitlines():
            line = raw.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, value = line.split("=", 1)
            key = key.strip()
            value = value.strip().strip('"').strip("'")
            os.environ.setdefault(key, value)
        return


class Tester:
    def __init__(self, *, skip_multipart: bool) -> None:
        self.skip_multipart = skip_multipart
        region = os.environ.get("OSS_REGION", "cn-hangzhou")
        self.bucket = os.environ["OSS_BUCKET"]
        endpoint = os.environ.get("OSS_ENDPOINT", f"https://oss-{region}.aliyuncs.com")
        addressing = os.environ.get("OSS_ADDRESSING_STYLE", "virtual")
        signature = os.environ.get("OSS_SIGNATURE_VERSION", "s3v4")

        self.client = boto3.client(
            "s3",
            endpoint_url=endpoint,
            region_name=region,
            aws_access_key_id=os.environ["ALIBABA_CLOUD_ACCESS_KEY_ID"],
            aws_secret_access_key=os.environ["ALIBABA_CLOUD_ACCESS_KEY_SECRET"],
            config=Config(
                signature_version=signature,
                s3={"addressing_style": addressing},
                request_checksum_calculation="when_required",
                response_checksum_validation="when_required",
                retries={"max_attempts": 1},
            ),
        )
        self.results: list[tuple[str, str, str, str]] = []
        self.run_id = time.strftime("%Y%m%d-%H%M%S") + "-" + uuid.uuid4().hex[:8]
        base_prefix = os.environ.get("OSS_PREFIX", "photos").rstrip("/")
        self.prefix = f"{base_prefix}/_access_test/{self.run_id}/"

    # -- helpers ---------------------------------------------------------
    def _record(self, name: str, expected: str, ok: bool, detail: str) -> None:
        self.results.append((name, expected, "PASS" if ok else "FAIL", detail))
        icon = "PASS" if ok else "FAIL"
        print(f"[{icon}] {name} (expect {expected}) - {detail}")

    def _access_denied(self, fn) -> tuple[bool, str]:
        try:
            fn()
        except ClientError as exc:
            code = str(exc.response.get("Error", {}).get("Code", ""))
            status = exc.response.get("ResponseMetadata", {}).get("HTTPStatusCode")
            if code in ("AccessDenied", "AllAccessDisabled") or status == 403:
                return True, f"denied: {code} (HTTP {status})"
            return False, f"unexpected error: {code} (HTTP {status})"
        except BotoCoreError as exc:
            return False, f"unexpected client error: {type(exc).__name__}"
        return False, "unexpectedly succeeded"

    def expect_allowed(self, name: str, fn) -> None:
        try:
            detail = fn()
            self._record(name, "allowed", True, detail or "ok")
        except (ClientError, BotoCoreError) as exc:
            if isinstance(exc, ClientError):
                code = exc.response.get("Error", {}).get("Code", "")
                status = exc.response.get("ResponseMetadata", {}).get("HTTPStatusCode")
                detail = f"{code} (HTTP {status})"
            else:
                detail = type(exc).__name__
            self._record(name, "allowed", False, detail)

    def expect_denied(self, name: str, fn) -> None:
        ok, detail = self._access_denied(fn)
        self._record(name, "denied", ok, detail)

    # -- tests -----------------------------------------------------------
    def run(self) -> int:
        body = b"pho access test " + self.run_id.encode()
        key = self.prefix + "hello.txt"
        obj_inc_prefix = f"{self.prefix}multipart.bin"
        version_id = None

        def put_object():
            resp = self.client.put_object(Bucket=self.bucket, Key=key, Body=body)
            nonlocal version_id
            version_id = resp.get("VersionId")
            return f"uploaded {key}"

        def get_object():
            resp = self.client.get_object(Bucket=self.bucket, Key=key)
            data = resp["Body"].read()
            if data != body:
                raise ValueError("read-back content mismatch")
            return f"downloaded {key}, {len(data)} bytes match"

        def list_prefix():
            resp = self.client.list_objects_v2(Bucket=self.bucket, Prefix=self.prefix)
            keys = [o["Key"] for o in resp.get("Contents", [])]
            if key not in keys:
                raise ValueError("uploaded object not listed")
            return f"listed {len(keys)} object(s) under {self.prefix}"

        def head_bucket():
            self.client.head_bucket(Bucket=self.bucket)
            return "bucket reachable"

        def list_buckets():
            resp = self.client.list_buckets()
            names = [b["Name"] for b in resp.get("Buckets", [])]
            if self.bucket not in names:
                raise ValueError("configured bucket not returned")
            return f"listed {len(names)} bucket(s), including {self.bucket}"

        def multipart():
            size = 5 * 1024 * 1024
            part = b"m" * size
            up = self.client.create_multipart_upload(Bucket=self.bucket, Key=obj_inc_prefix)
            upload_id = up["UploadId"]
            try:
                p = self.client.upload_part(
                    Bucket=self.bucket,
                    Key=obj_inc_prefix,
                    UploadId=upload_id,
                    PartNumber=1,
                    Body=part,
                )
                self.client.complete_multipart_upload(
                    Bucket=self.bucket,
                    Key=obj_inc_prefix,
                    UploadId=upload_id,
                    MultipartUpload={"Parts": [{"ETag": p["ETag"], "PartNumber": 1}]},
                )
            except Exception:
                try:
                    self.client.abort_multipart_upload(
                        Bucket=self.bucket, Key=obj_inc_prefix, UploadId=upload_id
                    )
                except Exception:
                    pass
                raise
            return f"multipart upload {size} bytes ok"

        # --- allowed operations ---
        self.expect_allowed("ListBuckets", list_buckets)
        self.expect_allowed("HeadBucket", head_bucket)
        self.expect_allowed("PutObject under own prefix", put_object)
        self.expect_allowed("GetObject under own prefix", get_object)
        self.expect_allowed("ListObjectsV2 under own prefix", list_prefix)
        if self.skip_multipart:
            print("[SKIP] Multipart upload (--skip-multipart)")
        else:
            self.expect_allowed("Multipart upload under own prefix", multipart)

        # --- denied operations ---
        self.expect_denied(
            "PutObject outside own prefix (index/)",
            lambda: self.client.put_object(
                Bucket=self.bucket, Key=f"index/_access_test_{self.run_id}.txt", Body=b"x"
            ),
        )
        self.expect_denied(
            "PutObject outside own user prefix (photos/_other_test)",
            lambda: self.client.put_object(
                Bucket=self.bucket,
                Key=f"photos/_other_test_{self.run_id}.txt",
                Body=b"x",
            ),
        )
        if version_id:
            self.expect_denied(
                "DeleteObjectVersion",
                lambda: self.client.delete_object(
                    Bucket=self.bucket, Key=key, VersionId=version_id
                ),
            )
        else:
            print("[SKIP] DeleteObjectVersion (no VersionId returned; is versioning enabled?)")
        self.expect_denied(
            "DeleteObject",
            lambda: self.client.delete_object(Bucket=self.bucket, Key=key),
        )
        self.expect_denied(
            "ListObjectsV2 on bucket root (no prefix)",
            lambda: self.client.list_objects_v2(Bucket=self.bucket),
        )
        self.expect_denied(
            "ListObjectsV2 outside own prefix (index/)",
            lambda: self.client.list_objects_v2(Bucket=self.bucket, Prefix="index/"),
        )
        self.expect_denied(
            "ListObjectsV2 outside own user prefix (photos/_other_test/)",
            lambda: self.client.list_objects_v2(
                Bucket=self.bucket, Prefix="photos/_other_test/"
            ),
        )

        # --- summary ---
        failed = [r for r in self.results if r[2] == "FAIL"]
        passed = len(self.results) - len(failed)
        print()
        print(f"Summary: {passed}/{len(self.results)} passed")
        print("Leftover test objects (cannot be deleted by this key; clean up as bucket owner):")
        print(f"  {key}")
        if not self.skip_multipart:
            print(f"  {obj_inc_prefix}")
        if failed:
            print("\nFailed checks:")
            for name, expected, _, detail in failed:
                print(f"  - {name}: expected {expected}, got {detail}")
            return 1
        return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--skip-multipart",
        action="store_true",
        default=os.environ.get("OSS_SKIP_MULTIPART") == "1",
        help="skip the 5 MiB multipart upload test",
    )
    args = parser.parse_args()

    load_dotenv()
    missing = [name for name in REQUIRED_ENV if not os.environ.get(name)]
    if missing:
        print("Missing required environment variables: " + ", ".join(missing), file=sys.stderr)
        print("Set them in the environment or in .env (see README).", file=sys.stderr)
        return 2

    print(f"Bucket: {os.environ['OSS_BUCKET']}  Region: {os.environ.get('OSS_REGION', 'cn-hangzhou')}")
    print("AccessKey: loaded from environment/.env (hidden)")
    try:
        return Tester(skip_multipart=args.skip_multipart).run()
    except (ClientError, BotoCoreError) as exc:
        # Do not dump request headers; they contain the signature.
        if isinstance(exc, ClientError):
            print(f"Fatal OSS error: {exc.response.get('Error', {}).get('Code')}", file=sys.stderr)
        else:
            print(f"Fatal client error: {type(exc).__name__}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
