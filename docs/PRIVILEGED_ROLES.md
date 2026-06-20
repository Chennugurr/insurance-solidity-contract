# Privileged Role Matrix

## Governance Defaults

Governed scripts use:

```text
TIMELOCK_DELAY = 2 days
proposer/canceller = SAFE_PROPOSER
executor = address(0)
temporary admin = deployer, renounced after setup
```

## Roles

| Contract | Role | Holder In Governed Path | Capability |
| --- | --- | --- | --- |
| `ProductRegistry` | `DEFAULT_ADMIN_ROLE` | `TimelockController` | Grant/revoke registry roles |
| `ProductRegistry` | `PRODUCT_MANAGER_ROLE` | `TimelockController` | Create products, deactivate products |
| `InsuranceCore` | `DEFAULT_ADMIN_ROLE` | `TimelockController` | Grant/revoke core roles |
| `InsuranceCore` | `PAUSER_ROLE` | `PAUSER_SAFE` | Pause/unpause policy operations |
| `InsurancePool` | `DEFAULT_ADMIN_ROLE` | `TimelockController` | Grant/revoke pool roles |
| `InsurancePool` | `CORE_ROLE` | `InsuranceCore` | Lock/release coverage, collect premiums, pay/refund |
| `InsurancePool` | `INSURER_ROLE` | `INSURER_SAFE` | Fund reserve, withdraw excess reserve |
| `InsurancePool` | `TREASURY_ROLE` | `TREASURY_SAFE` | Withdraw accrued protocol fees |
| `InsurancePool` | `PAUSER_ROLE` | `PAUSER_SAFE` | Pause/unpause pool operations |
| `ChainlinkPriceFeedOracle` | `DEFAULT_ADMIN_ROLE` | `TimelockController` | Grant/revoke adapter roles |
| `ChainlinkPriceFeedOracle` | `ORACLE_MANAGER_ROLE` | `TimelockController` | Register latest-price risk configs |
| `KeeperRecordedChainlinkOracle` | `DEFAULT_ADMIN_ROLE` | `TimelockController` | Grant/revoke recorded-oracle roles |
| `KeeperRecordedChainlinkOracle` | `ORACLE_MANAGER_ROLE` | `TimelockController` | Register recorded risk configs |
| `KeeperRecordedChainlinkOracle` | `KEEPER_ROLE` | `KEEPER_ADDRESS` | Record observations, finalize non-trigger results |
| `KeeperRecordedChainlinkOracle` | `PAUSER_ROLE` | `PAUSER_SAFE` | Pause/unpause recording and finalization |

## Operational Notes

- Product and oracle risk configuration should be scheduled and executed through the timelock.
- Keeper actions are not delayed, because recording must happen during risk windows.
- Treasury and insurer actions are operational but still restricted to configured safes/accounts.
- Deployer roles should be absent after governed setup completes.
