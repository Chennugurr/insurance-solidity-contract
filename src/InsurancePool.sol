// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {
    InsufficientAvailableReserve,
    InsufficientReserve,
    InvalidFeeRate,
    InvalidTokenDecimals,
    PaymentTokenRescueBlocked,
    ProductExposureExceeded,
    ZeroAddress,
    ZeroAmount
} from "./libraries/Errors.sol";

/// @title InsurancePool
/// @notice USDT-denominated reserve pool and protocol-fee accounting module.
contract InsurancePool is AccessControl, Pausable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    bytes32 public constant ADMIN_ROLE = DEFAULT_ADMIN_ROLE;
    bytes32 public constant INSURER_ROLE = keccak256("INSURER_ROLE");
    bytes32 public constant TREASURY_ROLE = keccak256("TREASURY_ROLE");
    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");
    bytes32 public constant CORE_ROLE = keccak256("CORE_ROLE");

    IERC20 public immutable paymentToken;
    uint8 public immutable paymentTokenDecimals;

    uint256 public totalLockedCoverage;
    uint256 public accruedProtocolFees;

    mapping(uint256 productId => uint256 exposure) public activeExposureByProduct;

    event ReserveFunded(address indexed funder, uint256 amount);
    event ExcessReserveWithdrawn(address indexed to, uint256 amount);
    event ProtocolFeesWithdrawn(address indexed to, uint256 amount);
    event CoverageLocked(uint256 indexed productId, uint256 amount);
    event CoverageReleased(uint256 indexed productId, uint256 amount);
    event ClaimPayoutSent(address indexed to, uint256 amount);
    event PremiumCollected(address indexed payer, uint256 grossPremium, uint256 protocolFee);
    event PremiumRefunded(address indexed to, uint256 refundAmount, uint256 protocolFeeRefund);
    event TokenRescued(address indexed token, address indexed to, uint256 amount);

    /// @notice Initializes the pool with a 6-decimal USDT-style payment token.
    /// @param paymentToken_ ERC-20 payment token address.
    /// @param admin Address receiving pool admin roles.
    constructor(address paymentToken_, address admin) {
        if (paymentToken_ == address(0) || admin == address(0)) revert ZeroAddress();

        uint8 decimals = IERC20Metadata(paymentToken_).decimals();
        if (decimals != 6) revert InvalidTokenDecimals();

        paymentToken = IERC20(paymentToken_);
        paymentTokenDecimals = decimals;

        _grantRole(ADMIN_ROLE, admin);
        _grantRole(INSURER_ROLE, admin);
        _grantRole(TREASURY_ROLE, admin);
        _grantRole(PAUSER_ROLE, admin);
    }

    /// @notice Funds the claim reserve. Allowed even while paused.
    /// @param amount Amount in payment-token smallest units.
    function fundReserve(uint256 amount) external onlyRole(INSURER_ROLE) nonReentrant {
        if (amount == 0) revert ZeroAmount();
        paymentToken.safeTransferFrom(msg.sender, address(this), amount);
        emit ReserveFunded(msg.sender, amount);
    }

    /// @notice Withdraws reserve that is not locked and not accrued as fees.
    /// @param to Recipient.
    /// @param amount Amount in payment-token smallest units.
    function withdrawExcessReserve(address to, uint256 amount)
        external
        onlyRole(INSURER_ROLE)
        whenNotPaused
        nonReentrant
    {
        if (to == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (getAvailableReserve() < amount) revert InsufficientAvailableReserve();

        paymentToken.safeTransfer(to, amount);
        emit ExcessReserveWithdrawn(to, amount);
    }

    /// @notice Withdraws accrued protocol fees to treasury.
    /// @param to Recipient.
    /// @param amount Amount in payment-token smallest units.
    function withdrawProtocolFees(address to, uint256 amount)
        external
        onlyRole(TREASURY_ROLE)
        whenNotPaused
        nonReentrant
    {
        if (to == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (amount > accruedProtocolFees) revert InsufficientReserve();
        if (paymentToken.balanceOf(address(this)) < totalLockedCoverage + amount) revert InsufficientReserve();

        accruedProtocolFees -= amount;
        paymentToken.safeTransfer(to, amount);
        emit ProtocolFeesWithdrawn(to, amount);
    }

    /// @notice Pulls a policy premium from a buyer and accrues the protocol-fee component.
    /// @param payer Buyer address.
    /// @param grossPremium Total premium paid.
    /// @param protocolFee Fee portion of the premium.
    function collectPremiumFrom(address payer, uint256 grossPremium, uint256 protocolFee)
        external
        onlyRole(CORE_ROLE)
        whenNotPaused
        nonReentrant
    {
        if (payer == address(0)) revert ZeroAddress();
        if (grossPremium == 0) revert ZeroAmount();
        if (protocolFee > grossPremium) revert InvalidFeeRate();

        paymentToken.safeTransferFrom(payer, address(this), grossPremium);
        accruedProtocolFees += protocolFee;
        emit PremiumCollected(payer, grossPremium, protocolFee);
    }

    /// @notice Locks reserve coverage for a newly purchased policy.
    /// @param productId Product identifier.
    /// @param coverageAmount Coverage amount to lock.
    /// @param productMaxActiveExposure Product-level exposure cap.
    function lockCoverage(uint256 productId, uint256 coverageAmount, uint256 productMaxActiveExposure)
        external
        onlyRole(CORE_ROLE)
        whenNotPaused
    {
        if (coverageAmount == 0) revert ZeroAmount();
        if (getAvailableReserve() < coverageAmount) revert InsufficientAvailableReserve();
        if (activeExposureByProduct[productId] + coverageAmount > productMaxActiveExposure) {
            revert ProductExposureExceeded();
        }

        totalLockedCoverage += coverageAmount;
        activeExposureByProduct[productId] += coverageAmount;
        emit CoverageLocked(productId, coverageAmount);
    }

    /// @notice Releases locked coverage without transferring payout.
    /// @param productId Product identifier.
    /// @param coverageAmount Coverage amount to release.
    function releaseCoverage(uint256 productId, uint256 coverageAmount) external onlyRole(CORE_ROLE) whenNotPaused {
        _releaseCoverage(productId, coverageAmount);
    }

    /// @notice Releases locked coverage and transfers payout to the policyholder.
    /// @param productId Product identifier.
    /// @param to Payout recipient.
    /// @param coverageAmount Payout and released coverage amount.
    function releaseAndPay(uint256 productId, address to, uint256 coverageAmount)
        external
        onlyRole(CORE_ROLE)
        whenNotPaused
        nonReentrant
    {
        if (to == address(0)) revert ZeroAddress();
        _releaseCoverage(productId, coverageAmount);
        if (paymentToken.balanceOf(address(this)) < coverageAmount) revert InsufficientReserve();
        paymentToken.safeTransfer(to, coverageAmount);
        emit ClaimPayoutSent(to, coverageAmount);
    }

    /// @notice Releases coverage and refunds a cancellable policy premium.
    /// @param productId Product identifier.
    /// @param to Refund recipient.
    /// @param coverageAmount Locked coverage to release.
    /// @param refundAmount Gross premium refund.
    /// @param protocolFeeRefund Fee accrual to reverse.
    function releaseAndRefund(
        uint256 productId,
        address to,
        uint256 coverageAmount,
        uint256 refundAmount,
        uint256 protocolFeeRefund
    ) external onlyRole(CORE_ROLE) whenNotPaused nonReentrant {
        if (to == address(0)) revert ZeroAddress();
        _releaseCoverage(productId, coverageAmount);
        if (protocolFeeRefund > accruedProtocolFees) revert InsufficientReserve();
        accruedProtocolFees -= protocolFeeRefund;
        if (refundAmount != 0) paymentToken.safeTransfer(to, refundAmount);
        emit PremiumRefunded(to, refundAmount, protocolFeeRefund);
    }

    /// @notice Rescues unrelated ERC-20 tokens sent to the pool by mistake.
    /// @param token Token to rescue. The configured payment token is blocked.
    /// @param to Recipient.
    /// @param amount Amount to rescue.
    function rescueToken(address token, address to, uint256 amount) external onlyRole(ADMIN_ROLE) nonReentrant {
        if (token == address(0) || to == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (token == address(paymentToken)) revert PaymentTokenRescueBlocked();
        IERC20(token).safeTransfer(to, amount);
        emit TokenRescued(token, to, amount);
    }

    /// @notice Pauses pool withdrawals, premium collection, locks, releases, and payouts.
    function pause() external onlyRole(PAUSER_ROLE) {
        _pause();
    }

    /// @notice Unpauses pool operations.
    function unpause() external onlyRole(PAUSER_ROLE) {
        _unpause();
    }

    /// @notice Returns the payment-token balance held by the pool.
    function getTokenBalance() public view returns (uint256) {
        return paymentToken.balanceOf(address(this));
    }

    /// @notice Returns token balance reserved for claims after subtracting accrued fees.
    function getClaimReserveBalance() public view returns (uint256) {
        uint256 balance = getTokenBalance();
        if (balance <= accruedProtocolFees) return 0;
        return balance - accruedProtocolFees;
    }

    /// @notice Returns reserve available for new coverage or excess reserve withdrawal.
    function getAvailableReserve() public view returns (uint256) {
        uint256 claimReserveBalance = getClaimReserveBalance();
        if (claimReserveBalance <= totalLockedCoverage) return 0;
        return claimReserveBalance - totalLockedCoverage;
    }

    /// @notice Returns total locked coverage.
    function getTotalLockedCoverage() external view returns (uint256) {
        return totalLockedCoverage;
    }

    /// @notice Returns active exposure for a product.
    /// @param productId Product identifier.
    function getActiveExposureByProduct(uint256 productId) external view returns (uint256) {
        return activeExposureByProduct[productId];
    }

    function _releaseCoverage(uint256 productId, uint256 coverageAmount) internal {
        if (coverageAmount == 0) revert ZeroAmount();
        if (coverageAmount > totalLockedCoverage) revert InsufficientReserve();
        if (coverageAmount > activeExposureByProduct[productId]) revert ProductExposureExceeded();

        totalLockedCoverage -= coverageAmount;
        activeExposureByProduct[productId] -= coverageAmount;
        emit CoverageReleased(productId, coverageAmount);
    }
}
