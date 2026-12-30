# Atlas architecture standard (Lucidchart)

Use the local Terraform roots, app code and ADRs as source of truth, not generic service diagrams. Create the editable Lucidchart document through the already connected Lucid MCP via Composio only after the owner approves the document creation. This lab has the sanitized Standard Import source diagrams/lucid-standard-import.json. The output is a three-page 1600x1000 document, with the site's amber header and neutral colors.

- Page 1: account and regional boundaries (Virginia primary, Ohio replica), VPC and two private AZs, where managed services actually live, explicit IAM/KMS security, endpoints, numbered traffic and replication, failure/monitoring routes.
- Page 2: numbered data path, exact S3 object version, CSV validation, conditional write, retry/duplicate/new version semantics, SQS dead-letter queue, recovery and evidence.
- Page 3: delivery, OIDC, trusted signing, reviewed plan/approval, live proof, same-session deletion preview and fingerprint, both-stage cleanup, regional verification, and owner-approved publishing.

No actual account IDs, credentials, customer data, private share links or unmeasured results appear in the diagram. Label as PLANNED until live deployment evidence; avoid implying full application failover. After creation, inspect pages, verify the links and layout, and export page 1 as SVG per site standard (if MCP only supports PNG, use Lucidchart's SVG export). Save image and private edit link locally. Public/view-only link and website publication need separate approval. For each future lab, reuse this three-page structure, update from actual code and verify that the diagram's arrows and service boundaries are accurate. Never publish the local SVG draft as Lucid-authored.
