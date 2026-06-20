// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseInsuranceTest} from "../BaseInsuranceTest.sol";
import {KeeperRecordedChainlinkOracle} from "../../src/oracles/KeeperRecordedChainlinkOracle.sol";
import {Types} from "../../src/libraries/Types.sol";
import {MockAggregatorV3} from "../mocks/MockAggregatorV3.sol";

contract RecordedOracleSettlementTest is BaseInsuranceTest {
    KeeperRecordedChainlinkOracle internal recordedOracle;
    MockAggregatorV3 internal feed;
    address internal keeper = address(0xB0B);

    function setUp() public override {
        super.setUp();
        recordedOracle = new KeeperRecordedChainlinkOracle(admin);
        feed = new MockAggregatorV3(8, 100_000_000);
        recordedOracle.grantRole(recordedOracle.KEEPER_ROLE(), keeper);
    }

    function testRecordedOracleTriggeredResultPaysClaim() public {
        (uint256 recordedProductId, uint48 startTime, uint48 endTime, bytes32 riskId, bytes32 externalRef) =
            _createRecordedRisk("recorded-pay");

        vm.prank(user);
        uint256 policyId = core.buyPolicy(recordedProductId, COVERAGE_AMOUNT, startTime, endTime, externalRef);

        vm.warp(startTime + 1);
        feed.setAnswer(98_000_000, block.timestamp);
        vm.prank(keeper);
        recordedOracle.recordLatest(riskId);

        uint256 beforeBalance = usdt.balanceOf(user);
        vm.prank(user);
        core.claim(policyId);

        assertEq(usdt.balanceOf(user), beforeBalance + COVERAGE_AMOUNT);
        assertEq(uint256(core.getPolicyStatus(policyId)), uint256(Types.PolicyStatus.Paid));
    }

    function testRecordedOracleFinalizedNonTriggerDeniesClaim() public {
        (uint256 recordedProductId, uint48 startTime, uint48 endTime, bytes32 riskId, bytes32 externalRef) =
            _createRecordedRisk("recorded-deny");

        vm.prank(user);
        uint256 policyId = core.buyPolicy(recordedProductId, COVERAGE_AMOUNT, startTime, endTime, externalRef);

        vm.warp(startTime + 1);
        feed.setAnswer(100_000_000, block.timestamp);
        vm.prank(keeper);
        recordedOracle.recordLatest(riskId);

        vm.warp(endTime + 1);
        vm.prank(keeper);
        recordedOracle.finalizeNoTrigger(riskId);

        vm.prank(user);
        core.claim(policyId);

        assertEq(uint256(core.getPolicyStatus(policyId)), uint256(Types.PolicyStatus.Denied));
        assertEq(pool.getActiveExposureByProduct(recordedProductId), 0);
    }

    function _createRecordedRisk(string memory label)
        internal
        returns (uint256 recordedProductId, uint48 startTime, uint48 endTime, bytes32 riskId, bytes32 externalRef)
    {
        Types.ProductConfig memory config = defaultProductConfig(address(recordedOracle));
        config.name = bytes32("RECORDED-DEPEG");
        config.riskSource = address(feed);

        vm.prank(productManager);
        recordedProductId = registry.createProduct(config);

        startTime = uint48(block.timestamp + 1 hours);
        endTime = startTime + 2 days;
        externalRef = keccak256(bytes(label));
        riskId = core.computeRiskId(
            recordedProductId,
            address(recordedOracle),
            address(feed),
            config.triggerDirection,
            config.triggerValue,
            startTime,
            endTime,
            externalRef
        );

        recordedOracle.registerRisk(
            riskId,
            address(feed),
            config.triggerDirection,
            config.triggerValue,
            startTime,
            endTime,
            config.oracleStalenessTolerance
        );
    }
}
