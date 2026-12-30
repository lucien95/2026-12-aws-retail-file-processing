# Failure test

**NOT YET EXECUTED** in AWS. Local unit tests are not evidence of the cloud integration.

After approval: upload app/sample-invalid.csv under incoming/ with a unique key. Record object version and upload time, Lambda retry logs, DLQ visible message count and alarm state/time. Verify the invalid version has no result. Upload corrected CSV as a new version; record its independent result and state. Do not redrive permanently invalid data without a remediation plan. Preserve DLQ evidence before approved teardown. Record elapsed time; never fabricate it.
