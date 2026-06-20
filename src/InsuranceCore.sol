// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IInsuranceCore} from "./interfaces/IInsuranceCore.sol";
import {IInsuranceOracle} from "./interfaces/IInsuranceOracle.sol";
import {IInsurancePool} from "./interfaces/IInsurancePool.sol";
import {IProductRegistry} from "./interfaces/IProductRegistry.sol";
import {BpsMath} from "./libraries/BpsMath.sol";
import {Types} from "./libraries/Types.sol";
import {
    ClaimAlreadySubmitted,
    ClaimAlreadySettled,
    ClaimWindowClosed,
    InsufficientAvailableReserve,
    InvalidCoverageAmount,
    InvalidDuration,
    InvalidPolicyStatus,
    InvalidProduct,
    InvalidTimeWindow,
    NotPolicyholder,
    OracleObservationOutsideCoverage,
    OracleResultMissing,
    OracleResultNotFinalized,
    PolicyNotActive,
    PolicyNotFound,
    ProductExposureExceeded,
    ProductInactive,
    ZeroAddress,
    ZeroAmount
} from "./libraries/Errors.sol";

/// @title InsuranceCore
/// @notice User-facing policy lifecycle for a USDT-denominated parametric insurance protocol.
contract InsuranceCore is AccessControl, Pausable, ReentrancyGuard, IInsuranceCore {
    using BpsMath for uint256;

    bytes32 public constant ADMIN_ROLE = DEFAULT_ADMIN_ROLE;
    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");

    IProductRegistry public immutable productRegistry;
    IInsurancePool public immutable insurancePool;

    uint256 public nextPolicyId = 1;

    mapping(uint256 policyId => Types.Policy policy) private _policies;

    event PolicyPurchased(
        uint256 indexed policyId,
        uint256 indexed productId,
        address indexed policyholder,
        bytes32 riskId,
        uint256 coverageAmount,
        uint256 premium
    );
    event ClaimSubmitted(uint256 indexed policyId, address indexed policyholder);
    event ClaimPaid(uint256 indexed policyId, address indexed policyholder, uint256 payoutAmount, bytes32 riskId);
    event ClaimDenied(uint256 indexed policyId, bytes32 riskId);
    event PolicyExpired(uint256 indexed policyId);
    event PolicyCancelled(uint256 indexed policyId, uint256 refundAmount);

    /// @notice Initializes the core with registry and pool modules.
    /// @param productRegistry_ Product registry address.
    /// @param insurancePool_ Reserve pool address.
    /// @param admin Address receiving core admin and pauser roles.
    constructor(address productRegistry_, address insurancePool_, address admin) {
        if (productRegistry_ == address(0) || insurancePool_ == address(0) || admin == address(0)) {
            revert ZeroAddress();
        }

        productRegistry = IProductRegistry(productRegistry_);
        insurancePool = IInsurancePool(insurancePool_);

        _grantRole(ADMIN_ROLE, admin);
        _grantRole(PAUSER_ROLE, admin);
    }

    /// @notice Buys a policy for an active product.
    /// @dev The buyer must approve the InsurancePool, because the pool is the only token custodian.
    /// @param productId Product identifier.
    /// @param coverageAmount Coverage amount in payment-token smallest units.
    /// @param startTime Coverage start timestamp.
    /// @param endTime Coverage end timestamp.
    /// @param externalRefHash Hash of any external reference, feed ID, or off-chain quote.
    /// @return policyId Newly allocated policy ID.
    function buyPolicy(
        uint256 productId,
        uint256 coverageAmount,
        uint48 startTime,
        uint48 endTime,
        bytes32 externalRefHash
    ) external override nonReentrant whenNotPaused returns (uint256 policyId) {
        if (msg.sender == address(0)) revert ZeroAddress();

        Types.Product memory product = productRegistry.getProduct(productId);
        _validateProductForPurchase(product, coverageAmount, startTime, endTime);

        uint48 duration = endTime - startTime;
        (uint256 grossPremium, uint256 protocolFee) = calculatePremium(productId, coverageAmount, duration);
        if (grossPremium == 0) revert ZeroAmount();

        if (insurancePool.getAvailableReserve() < coverageAmount) revert InsufficientAvailableReserve();
        if (insurancePool.getActiveExposureByProduct(productId) + coverageAmount > product.maxActiveExposure) {
            revert ProductExposureExceeded();
        }

        bytes32 riskId = computeRiskId({
            productId: productId,
            oracle: product.oracle,
            feedOrEventId: product.riskSource,
            direction: product.triggerDirection,
            triggerValue: product.triggerValue,
            startTime: startTime,
            endTime: endTime,
            externalRefHash: externalRefHash
        });
        bytes32 termsHash = computeTermsHash(
            productId,
            msg.sender,
            riskId,
            coverageAmount,
            grossPremium,
            protocolFee,
            startTime,
            endTime,
            externalRefHash
        );

        insurancePool.collectPremiumFrom(msg.sender, grossPremium, protocolFee);
        insurancePool.lockCoverage(productId, coverageAmount, product.maxActiveExposure);

        policyId = nextPolicyId++;
        _policies[policyId] = Types.Policy({
            id: policyId,
            productId: productId,
            policyholder: msg.sender,
            riskId: riskId,
            termsHash: termsHash,
            premium: grossPremium,
            protocolFee: protocolFee,
            coverageAmount: coverageAmount,
            startTime: startTime,
            endTime: endTime,
            purchasedAt: uint48(block.timestamp),
            claimedAt: 0,
            settledAt: 0,
            status: Types.PolicyStatus.Active
        });

        emit PolicyPurchased(policyId, productId, msg.sender, riskId, coverageAmount, grossPremium);
    }

    /// @notice Submits a claim for an active policy.
    /// @param policyId Policy identifier.
    function submitClaim(uint256 policyId) external override nonReentrant whenNotPaused {
        _submitClaim(policyId, msg.sender);
    }

    /// @notice Settles a previously submitted claim using the configured oracle result.
    /// @param policyId Policy identifier.
    function settleClaim(uint256 policyId) external override nonReentrant whenNotPaused {
        Types.Policy storage policy = _existingPolicy(policyId);
        if (policy.status != Types.PolicyStatus.ClaimSubmitted) revert InvalidPolicyStatus();
        _settleClaim(policy);
    }

    /// @notice Submits and settles a claim in one transaction.
    /// @param policyId Policy identifier.
    function claim(uint256 policyId) external override nonReentrant whenNotPaused {
        Types.Policy storage policy = _existingPolicy(policyId);
        if (policy.policyholder != msg.sender) revert NotPolicyholder();
        if (policy.status == Types.PolicyStatus.Active) {
            _submitClaim(policyId, msg.sender);
        } else if (policy.status != Types.PolicyStatus.ClaimSubmitted) {
            revert InvalidPolicyStatus();
        }
        _settleClaim(policy);
    }

    /// @notice Expires an active policy after its coverage and claim window have passed.
    /// @param policyId Policy identifier.
    function expirePolicy(uint256 policyId) external override nonReentrant {
        Types.Policy storage policy = _existingPolicy(policyId);
        if (policy.status != Types.PolicyStatus.Active) revert InvalidPolicyStatus();

        Types.Product memory product = productRegistry.getProduct(policy.productId);
        if (block.timestamp <= uint256(policy.endTime) + product.claimWindow) revert ClaimWindowClosed();

        policy.status = Types.PolicyStatus.Expired;
        policy.settledAt = uint48(block.timestamp);
        insurancePool.releaseCoverage(policy.productId, policy.coverageAmount);

        emit PolicyExpired(policyId);
    }

    /// @notice Cancels a policy before coverage starts and refunds the full premium.
    /// @param policyId Policy identifier.
    function cancelPolicy(uint256 policyId) external override nonReentrant whenNotPaused {
        Types.Policy storage policy = _existingPolicy(policyId);
        if (policy.policyholder != msg.sender) revert NotPolicyholder();
        if (policy.status != Types.PolicyStatus.Active) revert InvalidPolicyStatus();
        if (block.timestamp >= policy.startTime) revert InvalidTimeWindow();

        uint256 refundAmount = policy.premium;
        policy.status = Types.PolicyStatus.Cancelled;
        policy.settledAt = uint48(block.timestamp);

        insurancePool.releaseAndRefund(
            policy.productId, policy.policyholder, policy.coverageAmount, refundAmount, policy.protocolFee
        );

        emit PolicyCancelled(policyId, refundAmount);
    }

    /// @notice Pauses policy purchase, claim, settlement, and cancellation.
    function pause() external onlyRole(PAUSER_ROLE) {
        _pause();
    }

    /// @notice Unpauses policy operations.
    function unpause() external onlyRole(PAUSER_ROLE) {
        _unpause();
    }

    /// @notice Returns a policy. Nonexistent IDs return a zero-value policy.
    /// @param policyId Policy identifier.
    function getPolicy(uint256 policyId) external view override returns (Types.Policy memory policy) {
        policy = _policies[policyId];
    }

    /// @notice Returns a product from the registry.
    /// @param productId Product identifier.
    function getProduct(uint256 productId) external view override returns (Types.Product memory product) {
        product = productRegistry.getProduct(productId);
    }

    /// @notice Returns a policy status, or None for nonexistent policies.
    /// @param policyId Policy identifier.
    function getPolicyStatus(uint256 policyId) external view override returns (Types.PolicyStatus status) {
        status = _policies[policyId].status;
    }

    /// @notice Returns whether a policy has a finalized, triggered, in-window oracle result.
    /// @param policyId Policy identifier.
    function isClaimable(uint256 policyId) external view override returns (bool) {
        Types.Policy memory policy = _policies[policyId];
        if (policy.id == 0) return false;
        if (policy.status != Types.PolicyStatus.Active && policy.status != Types.PolicyStatus.ClaimSubmitted) {
            return false;
        }
        Types.Product memory product = productRegistry.getProduct(policy.productId);
        if (block.timestamp > uint256(policy.endTime) + product.claimWindow) return false;

        try IInsuranceOracle(product.oracle).getRiskResult(policy.riskId) returns (
            IInsuranceOracle.RiskResult memory result
        ) {
            return result.exists && result.finalized && result.triggered && result.observedAt >= policy.startTime
                && result.observedAt <= policy.endTime;
        } catch {
            return false;
        }
    }

    /// @notice Calculates gross premium and protocol fee for a product and coverage amount.
    /// @param productId Product identifier.
    /// @param coverageAmount Coverage amount in payment-token smallest units.
    /// @param duration Policy duration. Flat-rate products do not scale by duration; tiered products use annualized prorata pricing.
    function calculatePremium(uint256 productId, uint256 coverageAmount, uint48 duration)
        public
        view
        override
        returns (uint256 grossPremium, uint256 protocolFee)
    {
        Types.Product memory product = productRegistry.getProduct(productId);
        if (product.id == 0 || coverageAmount == 0 || duration == 0) return (0, 0);

        if (product.pricingModel == Types.PricingModel.DurationTiered) {
            Types.PremiumTier[] memory tiers = productRegistry.getPremiumTiers(productId);
            for (uint256 i = 0; i < tiers.length; ++i) {
                if (duration <= tiers[i].maxDuration) {
                    grossPremium = Math.mulDiv(
                        coverageAmount,
                        uint256(tiers[i].annualRateBps) * uint256(duration),
                        uint256(365 days) * BpsMath.BPS_DENOMINATOR,
                        Math.Rounding.Ceil
                    );
                    break;
                }
            }
        } else {
            grossPremium = coverageAmount.mulBps(product.premiumRateBps);
        }

        protocolFee = grossPremium.mulBps(product.protocolFeeRateBps);
    }

    /// @notice Returns the payout amount for an active or submitted policy.
    /// @param policyId Policy identifier.
    function calculatePayout(uint256 policyId) external view override returns (uint256) {
        Types.Policy memory policy = _policies[policyId];
        if (policy.id == 0) return 0;
        if (policy.status != Types.PolicyStatus.Active && policy.status != Types.PolicyStatus.ClaimSubmitted) return 0;
        return policy.coverageAmount;
    }

    /// @notice Returns the pool token balance.
    function getTokenBalance() external view returns (uint256) {
        return insurancePool.getTokenBalance();
    }

    /// @notice Returns claim reserve after accrued protocol fees.
    function getClaimReserveBalance() external view returns (uint256) {
        return insurancePool.getClaimReserveBalance();
    }

    /// @notice Returns reserve available for new coverage.
    function getAvailableReserve() external view returns (uint256) {
        return insurancePool.getAvailableReserve();
    }

    /// @notice Returns total locked coverage.
    function getTotalLockedCoverage() external view returns (uint256) {
        return insurancePool.getTotalLockedCoverage();
    }

    /// @notice Returns active exposure for a product.
    /// @param productId Product identifier.
    function getActiveExposureByProduct(uint256 productId) external view returns (uint256) {
        return insurancePool.getActiveExposureByProduct(productId);
    }

    /// @notice Computes a deterministic price-threshold risk ID.
    /// @param productId Product identifier.
    /// @param oracle Oracle adapter address.
    /// @param feedOrEventId Feed address or zero for manual/off-chain references.
    /// @param direction Trigger comparison direction.
    /// @param triggerValue Trigger threshold.
    /// @param startTime Coverage start timestamp.
    /// @param endTime Coverage end timestamp.
    /// @param externalRefHash Hash of an external reference.
    function computeRiskId(
        uint256 productId,
        address oracle,
        address feedOrEventId,
        Types.TriggerDirection direction,
        int256 triggerValue,
        uint48 startTime,
        uint48 endTime,
        bytes32 externalRefHash
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                block.chainid,
                productId,
                oracle,
                feedOrEventId,
                direction,
                triggerValue,
                startTime,
                endTime,
                externalRefHash
            )
        );
    }

    /// @notice Computes the immutable policy terms hash stored on purchase.
    function computeTermsHash(
        uint256 productId,
        address policyholder,
        bytes32 riskId,
        uint256 coverageAmount,
        uint256 grossPremium,
        uint256 protocolFee,
        uint48 startTime,
        uint48 endTime,
        bytes32 externalRefHash
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                block.chainid,
                productId,
                policyholder,
                riskId,
                coverageAmount,
                grossPremium,
                protocolFee,
                startTime,
                endTime,
                externalRefHash
            )
        );
    }

    function _submitClaim(uint256 policyId, address caller) internal {
        Types.Policy storage policy = _existingPolicy(policyId);
        if (policy.policyholder != caller) revert NotPolicyholder();
        if (policy.status == Types.PolicyStatus.ClaimSubmitted) revert ClaimAlreadySubmitted();
        if (policy.status != Types.PolicyStatus.Active) revert PolicyNotActive();
        _validateClaimWindow(policy);

        policy.status = Types.PolicyStatus.ClaimSubmitted;
        policy.claimedAt = uint48(block.timestamp);
        emit ClaimSubmitted(policyId, caller);
    }

    function _settleClaim(Types.Policy storage policy) internal {
        Types.Product memory product = productRegistry.getProduct(policy.productId);
        _validateClaimWindow(policy);

        IInsuranceOracle.RiskResult memory result = IInsuranceOracle(product.oracle).getRiskResult(policy.riskId);
        if (!result.exists) revert OracleResultMissing();
        if (!result.finalized) revert OracleResultNotFinalized();
        if (result.observedAt < policy.startTime || result.observedAt > policy.endTime) {
            revert OracleObservationOutsideCoverage();
        }

        policy.settledAt = uint48(block.timestamp);

        if (result.triggered) {
            policy.status = Types.PolicyStatus.Paid;
            insurancePool.releaseAndPay(policy.productId, policy.policyholder, policy.coverageAmount);
            emit ClaimPaid(policy.id, policy.policyholder, policy.coverageAmount, policy.riskId);
        } else {
            policy.status = Types.PolicyStatus.Denied;
            insurancePool.releaseCoverage(policy.productId, policy.coverageAmount);
            emit ClaimDenied(policy.id, policy.riskId);
        }
    }

    function _validateProductForPurchase(
        Types.Product memory product,
        uint256 coverageAmount,
        uint48 startTime,
        uint48 endTime
    ) internal view {
        if (product.id == 0) revert InvalidProduct();
        if (!product.active) revert ProductInactive();
        if (coverageAmount < product.minCoverageAmount || coverageAmount > product.maxCoverageAmount) {
            revert InvalidCoverageAmount();
        }
        if (startTime < block.timestamp) revert InvalidTimeWindow();
        if (endTime <= startTime) revert InvalidTimeWindow();
        uint48 duration = endTime - startTime;
        if (duration < product.minDuration || duration > product.maxDuration) revert InvalidDuration();
    }

    function _validateClaimWindow(Types.Policy memory policy) internal view {
        Types.Product memory product = productRegistry.getProduct(policy.productId);
        if (block.timestamp < policy.startTime || block.timestamp > uint256(policy.endTime) + product.claimWindow) {
            revert ClaimWindowClosed();
        }
    }

    function _existingPolicy(uint256 policyId) internal view returns (Types.Policy storage policy) {
        policy = _policies[policyId];
        if (policy.id == 0) revert PolicyNotFound();
        if (
            policy.status == Types.PolicyStatus.Paid || policy.status == Types.PolicyStatus.Denied
                || policy.status == Types.PolicyStatus.Expired || policy.status == Types.PolicyStatus.Cancelled
        ) {
            revert ClaimAlreadySettled();
        }
    }
}
