#!/usr/bin/env python3
"""Send a private owner notification after a successful TestFlight upload.

Uses only the Python standard library. The Gmail App Password is read from
GitHub Actions Secrets and is never printed or written to disk.
"""
from email.message import EmailMessage
import os
import smtplib
import ssl
import sys


def add_summary(message: str) -> None:
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary_path:
        with open(summary_path, "a", encoding="utf-8") as summary:
            summary.write(message + "\n")


password = os.environ.get("GMAIL_APP_PASSWORD", "").replace(" ", "")
if not password:
    warning = (
        "GMAIL_APP_PASSWORD is not configured; the upload succeeded, "
        "but the owner email notification was skipped. Add the repository "
        "Actions secret GMAIL_APP_PASSWORD to enable automatic email."
    )
    print(f"::warning::{warning}")
    add_summary(f"### Email notification skipped\n{warning}")
    sys.exit(0)

sender = os.environ.get("GMAIL_USERNAME", "hypapril@gmail.com")
recipient = os.environ.get("MOMENTS_NOTIFY_EMAIL", "hypapril@gmail.com")
version = os.environ.get("APP_VERSION", "unknown")
build = os.environ.get("BUILD_NUMBER", "unknown")
source_sha = os.environ.get("SOURCE_SHA", "unknown")
source_branch = os.environ.get("SOURCE_BRANCH", "unknown")
run_url = os.environ.get("RUN_URL", "https://github.com/EvieHe/moments/actions")
distribution = os.environ.get("DISTRIBUTION", "internal")

message = EmailMessage()
message["From"] = sender
message["To"] = recipient
message["Subject"] = f"[Moments TestFlight] {version} ({build}) uploaded — check export compliance"
message.set_content(
    f"""Moments TestFlight upload succeeded.

Version: {version} ({build})
Distribution: {distribution}
Source branch: {source_branch}
Source commit: {source_sha}
GitHub Actions run: {run_url}

Next step:
1. Open App Store Connect: https://appstoreconnect.apple.com/apps
2. Open Moments > TestFlight > iOS Builds and find {version} ({build}).
3. If the build shows Missing Compliance / Export Compliance Required,
   complete the export-compliance questions in App Store Connect.
4. Wait for Apple's processing to finish, then confirm the build is available
   to your internal tester group.

Important: this email confirms that the upload step succeeded. It does not
claim that Apple's processing is complete or that the build is already
installable. No export-compliance declaration is made automatically.

— Moments CI / TestFlight
"""
)

try:
    context = ssl.create_default_context()
    with smtplib.SMTP_SSL("smtp.gmail.com", 465, context=context, timeout=30) as smtp:
        smtp.login(sender, password)
        smtp.send_message(message)
except Exception as exc:  # Do not fail or invalidate a successful app upload.
    safe_error = f"{type(exc).__name__}: {exc}"
    print(f"::warning::TestFlight upload succeeded, but Gmail notification failed: {safe_error}")
    add_summary(f"### Email notification failed\nUpload succeeded; Gmail notification failed: {safe_error}")
    sys.exit(0)

print(f"Owner notification sent to {recipient}.")
add_summary(f"### Email notification sent\nSent TestFlight upload details to {recipient}.")
