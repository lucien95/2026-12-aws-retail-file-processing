# Atlas / cloudwithlucien architecture style (Lucidchart)

**Reference:** [SignalDesk Cloud Launch portfolio diagram](https://www.cloudwithlucien.com/work/signaldesk-cloud-launch). Match its native cloud iconography and visual system for all AWS and GCP projects, not generic text-box diagrams. The site has an existing 1600 × 1000 (16:10) card/figure constraint; retain that canvas and the thin amber header rule.

## Design contract
- One main, screen-shareable overview: delivery lane across the top (when relevant), runtime flow left to right underneath. Additional drill-down pages only when needed, never instead of the overview.
- Native Lucid service icon libraries: AWS 2024 named shapes and GCP 2021 named shapes. Keep recognisable provider colors. Use small, restrained white boxes only for CI steps, external actors, decisions and notes. No imitation service-shaped text boxes.
- SignalDesk palette: white canvas, light grey native containers (#F2F3F5), fine grey borders (#9AA0A6), dark text (#1B1F23), thin grey connectors. Amber (#E8A317) for key path or policy gates; no decorative shadows, gradients or dark banners.
- Use real native containers for account/region/VPC boundaries and clear service placement. Number the main flow, label each meaningful arrow with the operation, separate asynchronous replication from request paths. Never place an arrow behind a service label or through an unrelated service. Keep labels concise and enough space at 100% and in the portfolio thumbnail.
- Show implementation, security, failure/recovery, observability and cost trade-offs accurately, with no live claims until evidence exists. Show object replication as object replication, not application failover.
- Keep private account IDs, email addresses, credentials, customer data, unmeasured results and private edit links out of the public diagram.

## Project 001
Generate the one-page native AWS diagram source using:
```sh
python3 tools/build_lucid_portfolio_v2.py
```
This prepares `diagrams/lucid-portfolio-v2.json` and an ignored request in `out/lucid-portfolio-v2-request.json`. The older three-page import is a rejected draft, not the portfolio source. The corrected version uses the approved AWS/GCP visual style, separate delivery and runtime lanes, real native service icons, primary/replica region boundaries, private VPC, request flow, IAM/KMS, DLQ, CloudWatch, audit logs, budget and teardown.

## Delivery gate
Create a private Lucid document through the connected Lucid MCP only after owner approval. Import is create-only; preserve the original draft unless the owner authorizes deletion. Visually inspect the exported Lucid render for correct service classes, actual arrows, alignment, spelling, spacing, clipping, label contrast and accurate boundaries before calling it interview-ready. Export Current page to SVG in Lucid; crop to content and verify the 16:10 portfolio crop, viewBox and readability. A preview or local SVG is not a Lucid export. Publish only verified evidence after owner approval; use public view-only link only if separately approved.

Native Lucid import references:
- https://developer.lucid.co/docs/aws-2024-library
- https://developer.lucid.co/docs/gcp-2021-library
- https://developer.lucid.co/docs/container-library-si
- https://developer.lucid.co/docs/lines-si
