# Security

## Scope

In scope: contracts under `src/`, scripts, tests, and docs. Mocks are for testing and are not production contracts.

## Disclosure

This is a portfolio/demo repository. For a real deployment, use a private vulnerability disclosure process, independent audits, legal review, and operational runbooks.

## Assumptions

- Payment token is a 6-decimal USDT-style ERC-20.
- Product manager configures sane products and oracle adapters.
- Manual oracle reporters are trusted in demo environments.
- Chainlink feed choices are reviewed per network.
- Recorded oracle keepers are available during risk windows.
- Governed deployments transfer admin/config roles to a timelock controlled by safes/accounts.

## Known Limitations

- Flat-rate and duration-tiered premium math are implemented, but no actuarial model is included.
- No upgradeability in v1.
- No actuarial pricing, licensing, sanctions, KYC, claims operations, or compliance system.
- Latest-price Chainlink products do not prove historical window crossings.
- Fork scenario warps time around existing Chainlink feed observations for deterministic simulation.

## Static Analysis Notes

Foundry warns about timestamp comparisons; this protocol intentionally uses timestamps for coverage windows and oracle staleness, not randomness. Slither may flag role centralization; local/demo scripts accept that risk, while governed scripts mitigate it with Safe-style accounts and `TimelockController`.

Local Slither notes reviewed and excluded in `slither.config.json`:

- `arbitrary-send-erc20`: `InsurancePool.collectPremiumFrom` is callable only by `CORE_ROLE`; the user-facing core passes `msg.sender` as payer.
- `incorrect-equality`: zero policy IDs are sentinel values in read-only views.
- `unused-return`: Chainlink `startedAt` is intentionally unused; `updatedAt` and `answeredInRound` are the relevant safety fields.
- `reentrancy-benign`: `buyPolicy` is `nonReentrant`, and pool calls are role-gated; ordering follows the documented premium-pull then lock/store flow.
- `cyclomatic-complexity`: product validation is intentionally explicit and localized.

See also `docs/PRIVILEGED_ROLES.md`, `docs/STATIC_ANALYSIS.md`, and `docs/KNOWN_LIMITATIONS.md`.
