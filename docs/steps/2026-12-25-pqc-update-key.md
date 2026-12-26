**Update Now can check a second, post-quantum signature on a release, once Noah makes a key for it (2026-12-25, branch `pqc-update-key` from main at 91f081a).**
Noah, 2026-12-25: "One agent thing that I do want you to work on tonight is adding post-quantum cryptography past the first stage that we got to." This is step 5 of docs/post-quantum-plan.md (the plan comes with branch `pqc-measure`); the design is docs/one-click-update-plan.md's last section.

- No key was made and the signer was not run. `releaseQuantumKeys` is empty, and with it empty every path is as before: the check
  proves that the file is then not even looked at, whatever it is.
- Decisions: a missing file is refused by a Sill that has a key (else leaving it out would undo it); macOS before 26 goes on with the
  first key and says so in the log; no post-quantum file for a stop or a nightly, though the plan named both, with the reasons in the
  design.
- `sign-update.sh` reads the post-quantum keys from the recorded trust, never from the checkout, as it reads the first key's. The
  recorded trust has new lines, so the next release needs `--install-signer` first, with or without a new key.
