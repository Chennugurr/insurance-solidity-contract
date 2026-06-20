// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";
import {InsuranceCore} from "../src/InsuranceCore.sol";
import {InsurancePool} from "../src/InsurancePool.sol";
import {ProductRegistry} from "../src/ProductRegistry.sol";
import {ChainlinkPriceFeedOracle} from "../src/oracles/ChainlinkPriceFeedOracle.sol";
import {KeeperRecordedChainlinkOracle} from "../src/oracles/KeeperRecordedChainlinkOracle.sol";
import {MockUSDT} from "../test/mocks/MockUSDT.sol";

abstract contract GovernedDeploymentBase is Script {
    address internal constant ETHEREUM_MAINNET_USDT = 0xdAC17F958D2ee523a2206206994597C13D831ec7;

    struct GovernanceAccounts {
        address safeProposer;
        address insurerSafe;
        address treasurySafe;
        address pauserSafe;
        address keeper;
        uint256 timelockDelay;
    }

    struct GovernedContracts {
        ProductRegistry registry;
        InsurancePool pool;
        InsuranceCore core;
        ChainlinkPriceFeedOracle latestOracle;
        KeeperRecordedChainlinkOracle recordedOracle;
        TimelockController timelock;
    }

    function _loadGovernanceAccounts(address deployer) internal view returns (GovernanceAccounts memory accounts) {
        accounts = GovernanceAccounts({
            safeProposer: vm.envOr("SAFE_PROPOSER", deployer),
            insurerSafe: vm.envOr("INSURER_SAFE", deployer),
            treasurySafe: vm.envOr("TREASURY_SAFE", deployer),
            pauserSafe: vm.envOr("PAUSER_SAFE", deployer),
            keeper: vm.envOr("KEEPER_ADDRESS", deployer),
            timelockDelay: vm.envOr("TIMELOCK_DELAY", uint256(2 days))
        });

        require(accounts.safeProposer != address(0), "SAFE_PROPOSER zero");
        require(accounts.insurerSafe != address(0), "INSURER_SAFE zero");
        require(accounts.treasurySafe != address(0), "TREASURY_SAFE zero");
        require(accounts.pauserSafe != address(0), "PAUSER_SAFE zero");
        require(accounts.keeper != address(0), "KEEPER_ADDRESS zero");
    }

    function _deployGoverned(address paymentToken, address deployer, GovernanceAccounts memory accounts)
        internal
        returns (GovernedContracts memory deployed)
    {
        address[] memory proposers = new address[](1);
        proposers[0] = accounts.safeProposer;

        address[] memory executors = new address[](1);
        executors[0] = address(0);

        deployed.timelock = new TimelockController(accounts.timelockDelay, proposers, executors, deployer);
        deployed.latestOracle = new ChainlinkPriceFeedOracle(deployer);
        deployed.recordedOracle = new KeeperRecordedChainlinkOracle(deployer);
        deployed.registry = new ProductRegistry(deployer);
        deployed.pool = new InsurancePool(paymentToken, deployer);
        deployed.core = new InsuranceCore(address(deployed.registry), address(deployed.pool), deployer);

        _wireGovernance(deployed, deployer, accounts);
    }

    function _wireGovernance(GovernedContracts memory deployed, address deployer, GovernanceAccounts memory accounts)
        internal
    {
        deployed.pool.grantRole(deployed.pool.CORE_ROLE(), address(deployed.core));

        deployed.registry.grantRole(deployed.registry.ADMIN_ROLE(), address(deployed.timelock));
        deployed.pool.grantRole(deployed.pool.ADMIN_ROLE(), address(deployed.timelock));
        deployed.core.grantRole(deployed.core.ADMIN_ROLE(), address(deployed.timelock));
        deployed.latestOracle.grantRole(deployed.latestOracle.ADMIN_ROLE(), address(deployed.timelock));
        deployed.recordedOracle.grantRole(deployed.recordedOracle.ADMIN_ROLE(), address(deployed.timelock));

        deployed.registry.grantRole(deployed.registry.PRODUCT_MANAGER_ROLE(), address(deployed.timelock));
        deployed.latestOracle.grantRole(deployed.latestOracle.ORACLE_MANAGER_ROLE(), address(deployed.timelock));
        deployed.recordedOracle.grantRole(deployed.recordedOracle.ORACLE_MANAGER_ROLE(), address(deployed.timelock));

        deployed.pool.grantRole(deployed.pool.INSURER_ROLE(), accounts.insurerSafe);
        deployed.pool.grantRole(deployed.pool.TREASURY_ROLE(), accounts.treasurySafe);
        deployed.pool.grantRole(deployed.pool.PAUSER_ROLE(), accounts.pauserSafe);
        deployed.core.grantRole(deployed.core.PAUSER_ROLE(), accounts.pauserSafe);
        deployed.recordedOracle.grantRole(deployed.recordedOracle.PAUSER_ROLE(), accounts.pauserSafe);
        deployed.recordedOracle.grantRole(deployed.recordedOracle.KEEPER_ROLE(), accounts.keeper);

        deployed.registry.renounceRole(deployed.registry.PRODUCT_MANAGER_ROLE(), deployer);
        deployed.registry.renounceRole(deployed.registry.ADMIN_ROLE(), deployer);

        deployed.pool.renounceRole(deployed.pool.INSURER_ROLE(), deployer);
        deployed.pool.renounceRole(deployed.pool.TREASURY_ROLE(), deployer);
        deployed.pool.renounceRole(deployed.pool.PAUSER_ROLE(), deployer);
        deployed.pool.renounceRole(deployed.pool.ADMIN_ROLE(), deployer);

        deployed.core.renounceRole(deployed.core.PAUSER_ROLE(), deployer);
        deployed.core.renounceRole(deployed.core.ADMIN_ROLE(), deployer);

        deployed.latestOracle.renounceRole(deployed.latestOracle.ORACLE_MANAGER_ROLE(), deployer);
        deployed.latestOracle.renounceRole(deployed.latestOracle.ADMIN_ROLE(), deployer);

        deployed.recordedOracle.renounceRole(deployed.recordedOracle.ORACLE_MANAGER_ROLE(), deployer);
        deployed.recordedOracle.renounceRole(deployed.recordedOracle.KEEPER_ROLE(), deployer);
        deployed.recordedOracle.renounceRole(deployed.recordedOracle.PAUSER_ROLE(), deployer);
        deployed.recordedOracle.renounceRole(deployed.recordedOracle.ADMIN_ROLE(), deployer);

        deployed.timelock.renounceRole(deployed.timelock.DEFAULT_ADMIN_ROLE(), deployer);
    }

    function _logDeployment(
        string memory label,
        address paymentToken,
        GovernanceAccounts memory accounts,
        GovernedContracts memory deployed
    ) internal pure {
        console2.log(label);
        console2.log("PaymentToken", paymentToken);
        console2.log("TimelockController", address(deployed.timelock));
        console2.log("ProductRegistry", address(deployed.registry));
        console2.log("InsurancePool", address(deployed.pool));
        console2.log("InsuranceCore", address(deployed.core));
        console2.log("ChainlinkPriceFeedOracle", address(deployed.latestOracle));
        console2.log("KeeperRecordedChainlinkOracle", address(deployed.recordedOracle));
        console2.log("Timelock delay", accounts.timelockDelay);
        console2.log("Safe proposer", accounts.safeProposer);
        console2.log("Insurer safe", accounts.insurerSafe);
        console2.log("Treasury safe", accounts.treasurySafe);
        console2.log("Pauser safe", accounts.pauserSafe);
        console2.log("Keeper", accounts.keeper);
    }
}

contract DeployGovernedSepolia is GovernedDeploymentBase {
    function run() external {
        vm.startBroadcast();

        address deployer = msg.sender;
        GovernanceAccounts memory accounts = _loadGovernanceAccounts(deployer);
        MockUSDT usdt = new MockUSDT();
        GovernedContracts memory deployed = _deployGoverned(address(usdt), deployer, accounts);
        usdt.mint(accounts.insurerSafe, vm.envOr("MOCK_USDT_MINT", uint256(1_000_000e6)));

        vm.stopBroadcast();

        _logDeployment("Governed Sepolia deployment", address(usdt), accounts, deployed);
    }
}

contract DeployGovernedMainnetFork is GovernedDeploymentBase {
    function run() external {
        vm.startBroadcast();

        address deployer = msg.sender;
        GovernanceAccounts memory accounts = _loadGovernanceAccounts(deployer);
        GovernedContracts memory deployed = _deployGoverned(ETHEREUM_MAINNET_USDT, deployer, accounts);

        vm.stopBroadcast();

        _logDeployment("Governed mainnet-fork deployment", ETHEREUM_MAINNET_USDT, accounts, deployed);
    }
}
