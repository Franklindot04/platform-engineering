# 0004: Grype on a Syft SBOM

## Status

Accepted

## Context

Images need a vulnerability scan in CI before they are published. The trivy-action and setup-trivy repositories had their version tags rewritten to point at malicious commits in a supply-chain attack. Workflows that referenced those actions by tag ran the malicious code. Workflows that pinned the actions to a commit SHA did not.

## Decision

Generate the SBOM with Syft and scan that SBOM with Grype. The file that is attested to the image is the same file that was scanned.

Pin every action to a commit SHA, with the tag in a comment.

## Consequences

- SBOM generation and scanning come from one vendor, Anchore.
- Findings depend on the Grype vulnerability database at run time. The same image can pass one day and fail the next.
- Action updates need a new SHA, not only a new tag.
- Trivy can be added later if a second scanner is wanted.
