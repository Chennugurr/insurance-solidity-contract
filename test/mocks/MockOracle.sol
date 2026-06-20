// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IInsuranceOracle} from "../../src/interfaces/IInsuranceOracle.sol";

/// @title MockOracle
/// @notice Simple unrestricted oracle used in focused tests.
contract MockOracle is IInsuranceOracle {
    mapping(bytes32 riskId => RiskResult result) public results;

    function setResult(bytes32 riskId, RiskResult calldata result) external {
        results[riskId] = result;
    }

    function getRiskResult(bytes32 riskId) external view returns (RiskResult memory result) {
        result = results[riskId];
    }
}
