# Audit Scope

This repository has not received a third-party audit. This document defines the proposed scope for an external review.

## In Scope

- `src/InsuranceCore.sol`
- `src/InsurancePool.sol`
- `src/ProductRegistry.sol`
- `src/oracles/ManualResultOracle.sol`
- `src/oracles/ChainlinkPriceFeedOracle.sol`
- `src/oracles/KeeperRecordedChainlinkOracle.sol`
- `src/interfaces/`
- `src/libraries/`
- Deployment and operations scripts under `script/`
- Unit, integration, fork, and invariant tests under `test/`
- Security and operations docs under `docs/`

## Out of Scope

- Mocks under `test/mocks/`, except where they affect test validity.
- Legal, regulatory, licensing, sanctions, KYC, actuarial, and insurance operations review.
- Chainlink feed security itself.
- Safe signer security and off-chain keeper infrastructure.
- UI, indexing, analytics, and off-chain quote systems, because they are not implemented here.

## Review Priorities

- Reserve solvency and payout accounting.
- Policy lifecycle state transitions.
- Duration-tiered premium math and fee accounting.
- Oracle finality, staleness, and coverage-window validation.
- Keeper-recorded observation trust assumptions.
- Timelock and role administration.
- ERC-20 and USDT compatibility.
- Reentrancy, denial of service, and privileged-action abuse.

## Deliverables Requested

- Findings with severity, likelihood, impact, and affected code references.
- Suggested fixes and residual risk after remediation.
- Confirmation of reviewed commit hash and exact tool versions used.
- Notes on assumptions that require business, legal, or operations decisions.
