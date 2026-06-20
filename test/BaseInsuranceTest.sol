// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {InsuranceCore} from "../src/InsuranceCore.sol";
import {InsurancePool} from "../src/InsurancePool.sol";
import {ProductRegistry} from "../src/ProductRegistry.sol";
import {ManualResultOracle} from "../src/oracles/ManualResultOracle.sol";
import {Types} from "../src/libraries/Types.sol";
import {MockUSDT} from "./mocks/MockUSDT.sol";

contract BaseInsuranceTest is Test {
    uint256 internal constant USDT = 1e6;
    uint256 internal constant RESERVE_AMOUNT = 10_000 * USDT;
    uint256 internal constant COVERAGE_AMOUNT = 100 * USDT;
    bytes32 internal constant EXTERNAL_REF = keccak256("demo-risk-ref");

    address internal admin = address(this);
    address internal insurer = address(0x1001);
    address internal treasury = address(0x1002);
    address internal productManager = address(0x1003);
    address internal oracleReporter = address(0x1004);
    address internal user = address(0x2001);
    address internal user2 = address(0x2002);
    address internal attacker = address(0xBAD);

    MockUSDT internal usdt;
    ManualResultOracle internal oracle;
    ProductRegistry internal registry;
    InsurancePool internal pool;
    InsuranceCore internal core;
    uint256 internal productId;

    function setUp() public virtual {
        vm.warp(1_700_000_000);

        usdt = new MockUSDT();
        oracle = new ManualResultOracle(admin);
        registry = new ProductRegistry(admin);
        pool = new InsurancePool(address(usdt), admin);
        core = new InsuranceCore(address(registry), address(pool), admin);

        registry.grantRole(registry.PRODUCT_MANAGER_ROLE(), productManager);
        pool.grantRole(pool.CORE_ROLE(), address(core));
        pool.grantRole(pool.INSURER_ROLE(), insurer);
        pool.grantRole(pool.TREASURY_ROLE(), treasury);
        oracle.grantRole(oracle.ORACLE_ROLE(), oracleReporter);

        usdt.mint(insurer, RESERVE_AMOUNT * 2);
        usdt.mint(user, 10_000 * USDT);
        usdt.mint(user2, 10_000 * USDT);

        vm.prank(insurer);
        usdt.approve(address(pool), type(uint256).max);
        vm.prank(user);
        usdt.approve(address(pool), type(uint256).max);
        vm.prank(user2);
        usdt.approve(address(pool), type(uint256).max);

        productId = createDefaultProduct();
        fundReserve(RESERVE_AMOUNT);
    }

    function createDefaultProduct() internal returns (uint256) {
        Types.ProductConfig memory config = defaultProductConfig(address(oracle));
        vm.prank(productManager);
        return registry.createProduct(config);
    }

    function defaultProductConfig(address oracleAddress) internal pure returns (Types.ProductConfig memory) {
        return Types.ProductConfig({
            name: bytes32("ETH-USDT-DEPEG"),
            oracle: oracleAddress,
            riskSource: address(0),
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

    function fundReserve(uint256 amount) internal {
        vm.prank(insurer);
        pool.fundReserve(amount);
    }

    function buyDefaultPolicy(address buyer) internal returns (uint256 policyId) {
        return buyPolicy(buyer, COVERAGE_AMOUNT, uint48(block.timestamp + 1 hours), uint48(block.timestamp + 2 days));
    }

    function buyPolicy(address buyer, uint256 coverage, uint48 startTime, uint48 endTime)
        internal
        returns (uint256 policyId)
    {
        vm.prank(buyer);
        policyId = core.buyPolicy(productId, coverage, startTime, endTime, EXTERNAL_REF);
    }

    function submitManualResult(uint256 policyId_, bool triggered, bool finalized) internal {
        Types.Policy memory policy = core.getPolicy(policyId_);
        vm.prank(oracleReporter);
        oracle.submitResult(
            policy.riskId,
            triggered,
            policy.startTime + 1,
            keccak256(abi.encode("source", policyId_, triggered)),
            triggered ? int256(98_000_000) : int256(101_000_000),
            finalized
        );
    }

    function warpIntoCoverage(uint256 policyId_) internal {
        Types.Policy memory policy = core.getPolicy(policyId_);
        vm.warp(policy.startTime + 2);
    }
}
