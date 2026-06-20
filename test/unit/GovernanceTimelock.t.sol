// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";
import {InsuranceCore} from "../../src/InsuranceCore.sol";
import {InsurancePool} from "../../src/InsurancePool.sol";
import {ProductRegistry} from "../../src/ProductRegistry.sol";
import {KeeperRecordedChainlinkOracle} from "../../src/oracles/KeeperRecordedChainlinkOracle.sol";
import {Types} from "../../src/libraries/Types.sol";
import {MockAggregatorV3} from "../mocks/MockAggregatorV3.sol";
import {MockUSDT} from "../mocks/MockUSDT.sol";

contract GovernanceTimelockTest is Test {
    uint256 internal constant USDT = 1e6;
    uint256 internal constant TIMELOCK_DELAY = 2 days;

    address internal deployer = address(this);
    address internal safeProposer = address(0x5001);
    address internal insurerSafe = address(0x5002);
    address internal treasurySafe = address(0x5003);
    address internal pauserSafe = address(0x5004);
    address internal keeper = address(0x5005);

    MockUSDT internal usdt;
    MockAggregatorV3 internal feed;
    ProductRegistry internal registry;
    InsurancePool internal pool;
    InsuranceCore internal core;
    KeeperRecordedChainlinkOracle internal recordedOracle;
    TimelockController internal timelock;

    function setUp() public {
        vm.warp(1_700_000_000);

        address[] memory proposers = new address[](1);
        proposers[0] = safeProposer;
        address[] memory executors = new address[](1);
        executors[0] = address(0);

        timelock = new TimelockController(TIMELOCK_DELAY, proposers, executors, deployer);
        usdt = new MockUSDT();
        feed = new MockAggregatorV3(8, 100_000_000);
        registry = new ProductRegistry(deployer);
        pool = new InsurancePool(address(usdt), deployer);
        core = new InsuranceCore(address(registry), address(pool), deployer);
        recordedOracle = new KeeperRecordedChainlinkOracle(deployer);

        _wireGovernance();
        usdt.mint(insurerSafe, 10_000 * USDT);
    }

    function testTimelockReceivesAdminAndConfigRolesAndDeployerIsRenounced() public view {
        assertTrue(timelock.hasRole(timelock.PROPOSER_ROLE(), safeProposer));
        assertTrue(timelock.hasRole(timelock.CANCELLER_ROLE(), safeProposer));
        assertTrue(timelock.hasRole(timelock.EXECUTOR_ROLE(), address(0)));
        assertFalse(timelock.hasRole(timelock.DEFAULT_ADMIN_ROLE(), deployer));

        assertTrue(registry.hasRole(registry.ADMIN_ROLE(), address(timelock)));
        assertTrue(registry.hasRole(registry.PRODUCT_MANAGER_ROLE(), address(timelock)));
        assertFalse(registry.hasRole(registry.ADMIN_ROLE(), deployer));
        assertFalse(registry.hasRole(registry.PRODUCT_MANAGER_ROLE(), deployer));

        assertTrue(recordedOracle.hasRole(recordedOracle.ADMIN_ROLE(), address(timelock)));
        assertTrue(recordedOracle.hasRole(recordedOracle.ORACLE_MANAGER_ROLE(), address(timelock)));
        assertFalse(recordedOracle.hasRole(recordedOracle.ORACLE_MANAGER_ROLE(), deployer));
    }

    function testProductAndOracleConfigurationRequireTimelockScheduleAndExecute() public {
        Types.ProductConfig memory config = _productConfig();

        vm.expectRevert();
        registry.createProduct(config);

        bytes memory createProductCall = abi.encodeCall(ProductRegistry.createProduct, (config));
        _scheduleAndExecute(address(registry), createProductCall, keccak256("create-product"));

        Types.Product memory product = registry.getProduct(1);
        assertEq(product.id, 1);
        assertEq(product.oracle, address(recordedOracle));

        bytes32 riskId = keccak256("governed-risk");
        vm.expectRevert();
        recordedOracle.registerRisk(
            riskId,
            address(feed),
            Types.TriggerDirection.BelowOrEqual,
            99_000_000,
            uint48(block.timestamp + 1 days),
            uint48(block.timestamp + 2 days),
            1 days
        );

        bytes memory registerRiskCall = abi.encodeCall(
            KeeperRecordedChainlinkOracle.registerRisk,
            (
                riskId,
                address(feed),
                Types.TriggerDirection.BelowOrEqual,
                99_000_000,
                uint48(block.timestamp + 1 days),
                uint48(block.timestamp + 2 days),
                uint48(1 days)
            )
        );
        _scheduleAndExecute(address(recordedOracle), registerRiskCall, keccak256("register-risk"));

        (bool exists,,,,,,) = recordedOracle.riskConfigs(riskId);
        assertTrue(exists);
    }

    function testOperationalRolesRemainDirectlyUsable() public {
        vm.startPrank(insurerSafe);
        usdt.approve(address(pool), 1_000 * USDT);
        pool.fundReserve(1_000 * USDT);
        vm.stopPrank();

        assertEq(pool.getAvailableReserve(), 1_000 * USDT);

        vm.prank(pauserSafe);
        core.pause();
        assertTrue(core.paused());

        bytes32 riskId = keccak256("keeper-risk");
        uint48 startTime = uint48(block.timestamp + TIMELOCK_DELAY + 1 hours);
        uint48 endTime = startTime + 2 days;
        bytes memory registerRiskCall = abi.encodeCall(
            KeeperRecordedChainlinkOracle.registerRisk,
            (riskId, address(feed), Types.TriggerDirection.BelowOrEqual, 99_000_000, startTime, endTime, uint48(1 days))
        );
        _scheduleAndExecute(address(recordedOracle), registerRiskCall, keccak256("register-keeper-risk"));

        vm.warp(startTime + 1);
        feed.setAnswer(98_000_000, block.timestamp);
        vm.prank(keeper);
        recordedOracle.recordLatest(riskId);

        assertTrue(recordedOracle.getRiskResult(riskId).triggered);
    }

    function _wireGovernance() internal {
        pool.grantRole(pool.CORE_ROLE(), address(core));

        registry.grantRole(registry.ADMIN_ROLE(), address(timelock));
        pool.grantRole(pool.ADMIN_ROLE(), address(timelock));
        core.grantRole(core.ADMIN_ROLE(), address(timelock));
        recordedOracle.grantRole(recordedOracle.ADMIN_ROLE(), address(timelock));

        registry.grantRole(registry.PRODUCT_MANAGER_ROLE(), address(timelock));
        recordedOracle.grantRole(recordedOracle.ORACLE_MANAGER_ROLE(), address(timelock));

        pool.grantRole(pool.INSURER_ROLE(), insurerSafe);
        pool.grantRole(pool.TREASURY_ROLE(), treasurySafe);
        pool.grantRole(pool.PAUSER_ROLE(), pauserSafe);
        core.grantRole(core.PAUSER_ROLE(), pauserSafe);
        recordedOracle.grantRole(recordedOracle.PAUSER_ROLE(), pauserSafe);
        recordedOracle.grantRole(recordedOracle.KEEPER_ROLE(), keeper);

        registry.renounceRole(registry.PRODUCT_MANAGER_ROLE(), deployer);
        registry.renounceRole(registry.ADMIN_ROLE(), deployer);
        pool.renounceRole(pool.INSURER_ROLE(), deployer);
        pool.renounceRole(pool.TREASURY_ROLE(), deployer);
        pool.renounceRole(pool.PAUSER_ROLE(), deployer);
        pool.renounceRole(pool.ADMIN_ROLE(), deployer);
        core.renounceRole(core.PAUSER_ROLE(), deployer);
        core.renounceRole(core.ADMIN_ROLE(), deployer);
        recordedOracle.renounceRole(recordedOracle.ORACLE_MANAGER_ROLE(), deployer);
        recordedOracle.renounceRole(recordedOracle.KEEPER_ROLE(), deployer);
        recordedOracle.renounceRole(recordedOracle.PAUSER_ROLE(), deployer);
        recordedOracle.renounceRole(recordedOracle.ADMIN_ROLE(), deployer);
        timelock.renounceRole(timelock.DEFAULT_ADMIN_ROLE(), deployer);
    }

    function _scheduleAndExecute(address target, bytes memory data, bytes32 salt) internal {
        vm.prank(safeProposer);
        timelock.schedule(target, 0, data, bytes32(0), salt, TIMELOCK_DELAY);

        vm.warp(block.timestamp + TIMELOCK_DELAY);
        timelock.execute(target, 0, data, bytes32(0), salt);
    }

    function _productConfig() internal view returns (Types.ProductConfig memory) {
        return Types.ProductConfig({
            name: bytes32("GOV-DEPEG"),
            oracle: address(recordedOracle),
            riskSource: address(feed),
            minCoverageAmount: 10 * USDT,
            maxCoverageAmount: 1_000 * USDT,
            premiumRateBps: 500,
            protocolFeeRateBps: 1_000,
            minDuration: 1 days,
            maxDuration: 30 days,
            claimWindow: 7 days,
            oracleStalenessTolerance: 1 days,
            maxActiveExposure: 5_000 * USDT,
            triggerDirection: Types.TriggerDirection.BelowOrEqual,
            pricingModel: Types.PricingModel.FlatRate,
            triggerValue: 99_000_000
        });
    }
}
