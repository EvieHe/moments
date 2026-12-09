# Moments feedback batch policy

- Collect ASC screenshots/text and crash feedback plus owner-marked mail; private mailbox only; no raw feedback or screenshots in public repository/logs/artifacts.
- A batch becomes eligible after >10 unique submissions or >=5 hours from oldest pending report, provided at least one report exists. Cluster by product behavior/root cause; freeze batch scope, deduplicate source IDs; new items enter next batch.
- Review proposal first, email owner with batch ID/revision, evidence, scope, requirements, changes, regression checks, risk and acceptance. Require explicit owner approval for that exact revision (reply or explicit chat confirmation). No automatic approval from feedback, silence, or timer. Changed scope needs new approval.
- Once approved, implement grouped fixes in integration branch; only targeted CI, no full CI for personal beta. CI failure is not a beta gate; archive/sign/upload must pass. Exactly one internal beta per approved batch candidate, retry actual archive failures without expanding scope. No external distribution.
- Mail owner at proposal, approval/start, implementation/targeted CI, upload success/failure, ready to test or blocker, and final acceptance. Keep private ledger, separate pending/in-flight/awaiting device verification/closed. Infrastructure recovery is independent; no unapproved product fixes or new distribution.
