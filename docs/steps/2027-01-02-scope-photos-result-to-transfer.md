**Keep Save to Photos results with their transfer (branch `scope-photos-result-to-transfer` from main at 68619031).**

In #909, the next incoming transfer could inherit the previous transfer's Photos result. That hid its own Save to Photos button. Clear the displayed result when the transfer serial changes, and publish a completion only while its own transfer is current. Successful automatic saves still clean up their own files.

A local Swift harness with a stubbed Photos callback covered a current completion, a previously displayed result followed by a new transfer, and an old completion arriving after a new transfer. On main the last two failed. All three passed with the fix. Device testing is pending.
