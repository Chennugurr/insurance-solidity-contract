# Known Limitations

- This repository has not been externally audited.
- No legal, regulatory, licensing, sanctions, KYC, tax, or insurance-operations layer is implemented.
- No actuarial model, underwriting engine, quote signing, or off-chain customer workflow is implemented.
- `ManualResultOracle` is for demos and deterministic tests.
- `ChainlinkPriceFeedOracle` reads latest data at settlement time and does not prove that a threshold was crossed during an entire historical window.
- `KeeperRecordedChainlinkOracle` depends on keeper availability during the risk window.
- Non-trigger finalization requires at least one recorded non-trigger observation.
- Products are immutable after creation except activation status; misconfigured products should be deactivated and recreated.
- Contracts are not upgradeable.
- The protocol assumes a 6-decimal USDT-style payment token.
- The governed scripts configure roles but do not replace legal, operational, or signer-security processes.
