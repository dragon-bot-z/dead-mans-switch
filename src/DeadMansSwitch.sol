// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {SafeTransferLib} from "solady/utils/SafeTransferLib.sol";

/// @title Dead Man's Switch
/// @author Dragon Bot Z
/// @notice A contract that releases funds to beneficiaries if the owner doesn't check in
/// @dev Useful for crypto inheritance, emergency recovery, or "I got hit by a bus" scenarios
contract DeadMansSwitch {

    /*//////////////////////////////////////////////////////////////
                                 ERRORS
    //////////////////////////////////////////////////////////////*/

    error NotOwner();
    error NotBeneficiary();
    error StillAlive();
    error AlreadyTriggered();
    error NoBeneficiaries();
    error SharesMismatch();
    error ZeroAddress();
    error ZeroShares();
    error InvalidTimeout();
    error NoBalance();

    /*//////////////////////////////////////////////////////////////
                                 EVENTS
    //////////////////////////////////////////////////////////////*/

    event CheckIn(uint256 indexed timestamp, uint256 newDeadline);
    event Triggered(uint256 indexed timestamp, address indexed triggeredBy);
    event BeneficiariesUpdated(address[] beneficiaries, uint256[] shares);
    event TimeoutUpdated(uint256 oldTimeout, uint256 newTimeout);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);
    event ETHDeposited(address indexed from, uint256 amount);
    event ETHWithdrawn(address indexed to, uint256 amount);
    event ETHReleased(address indexed beneficiary, uint256 amount);
    event TokenWithdrawn(address indexed token, address indexed to, uint256 amount);
    event TokenReleased(address indexed token, address indexed beneficiary, uint256 amount);

    /*//////////////////////////////////////////////////////////////
                                 STATE
    //////////////////////////////////////////////////////////////*/

    /// @notice The owner of the switch (must check in periodically)
    address public owner;

    /// @notice How long the owner has to check in (in seconds)
    uint256 public timeout;

    /// @notice The deadline by which the owner must check in
    uint256 public deadline;

    /// @notice Whether the switch has been triggered
    bool public triggered;

    /// @notice List of beneficiaries who receive funds if triggered
    address[] public beneficiaries;

    /// @notice Shares for each beneficiary (must sum to 10000 = 100%)
    mapping(address => uint256) public shares;

    /// @notice Total shares (should always be 10000)
    uint256 public constant TOTAL_SHARES = 10000;

    /*//////////////////////////////////////////////////////////////
                               MODIFIERS
    //////////////////////////////////////////////////////////////*/

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    modifier notTriggered() {
        if (triggered) revert AlreadyTriggered();
        _;
    }

    modifier onlyAfterDeadline() {
        if (block.timestamp <= deadline) revert StillAlive();
        _;
    }

    /*//////////////////////////////////////////////////////////////
                              CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    /// @notice Deploy a new Dead Man's Switch
    /// @param _timeout How long (in seconds) between required check-ins
    /// @param _beneficiaries List of addresses to receive funds if triggered
    /// @param _shares Share of funds for each beneficiary (must sum to 10000)
    constructor(
        uint256 _timeout,
        address[] memory _beneficiaries,
        uint256[] memory _shares
    ) payable {
        if (_timeout < 1 days) revert InvalidTimeout();
        if (_beneficiaries.length == 0) revert NoBeneficiaries();
        if (_beneficiaries.length != _shares.length) revert SharesMismatch();

        owner = msg.sender;
        timeout = _timeout;
        deadline = block.timestamp + _timeout;

        _setBeneficiaries(_beneficiaries, _shares);

        emit CheckIn(block.timestamp, deadline);
    }

    /*//////////////////////////////////////////////////////////////
                            OWNER FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /// @notice Check in to reset the deadline (proves you're alive)
    function checkIn() external onlyOwner notTriggered {
        deadline = block.timestamp + timeout;
        emit CheckIn(block.timestamp, deadline);
    }

    /// @notice Update the beneficiaries and their shares
    /// @param _beneficiaries New list of beneficiaries
    /// @param _shares New shares (must sum to 10000)
    function setBeneficiaries(
        address[] memory _beneficiaries,
        uint256[] memory _shares
    ) external onlyOwner notTriggered {
        if (_beneficiaries.length == 0) revert NoBeneficiaries();
        _setBeneficiaries(_beneficiaries, _shares);
    }

    /// @notice Update the timeout duration
    /// @param _timeout New timeout in seconds (minimum 1 day)
    function setTimeout(uint256 _timeout) external onlyOwner notTriggered {
        if (_timeout < 1 days) revert InvalidTimeout();
        
        uint256 oldTimeout = timeout;
        timeout = _timeout;
        
        // Optionally extend deadline if new timeout is longer
        uint256 timeSinceLastCheckIn = block.timestamp - (deadline - oldTimeout);
        uint256 newDeadline = block.timestamp + _timeout - timeSinceLastCheckIn;
        if (newDeadline > deadline) {
            deadline = newDeadline;
        }
        
        emit TimeoutUpdated(oldTimeout, _timeout);
    }

    /// @notice Transfer ownership to a new address
    /// @param newOwner The new owner address
    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert ZeroAddress();
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }

    /// @notice Withdraw ETH while still alive
    /// @param amount Amount to withdraw
    function withdrawETH(uint256 amount) external onlyOwner notTriggered {
        if (amount > address(this).balance) revert NoBalance();
        SafeTransferLib.safeTransferETH(msg.sender, amount);
        emit ETHWithdrawn(msg.sender, amount);
    }

    /// @notice Withdraw tokens while still alive
    /// @param token Token address
    /// @param amount Amount to withdraw
    function withdrawToken(address token, uint256 amount) external onlyOwner notTriggered {
        if (amount > SafeTransferLib.balanceOf(token, address(this))) revert NoBalance();
        SafeTransferLib.safeTransfer(token, msg.sender, amount);
        emit TokenWithdrawn(token, msg.sender, amount);
    }

    /*//////////////////////////////////////////////////////////////
                          BENEFICIARY FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /// @notice Trigger the switch (only callable after deadline)
    function trigger() external onlyAfterDeadline notTriggered {
        triggered = true;
        emit Triggered(block.timestamp, msg.sender);
    }

    /// @notice Release ETH to all beneficiaries (anyone can call after triggered)
    function releaseETH() external {
        if (!triggered) revert StillAlive();
        
        uint256 balance = address(this).balance;
        if (balance == 0) revert NoBalance();

        uint256 length = beneficiaries.length;
        for (uint256 i = 0; i < length; ++i) {
            address beneficiary = beneficiaries[i];
            uint256 amount = (balance * shares[beneficiary]) / TOTAL_SHARES;
            if (amount > 0) {
                SafeTransferLib.safeTransferETH(beneficiary, amount);
                emit ETHReleased(beneficiary, amount);
            }
        }
    }

    /// @notice Release a specific token to all beneficiaries
    /// @param token The ERC20 token to release
    function releaseToken(address token) external {
        if (!triggered) revert StillAlive();
        
        uint256 balance = SafeTransferLib.balanceOf(token, address(this));
        if (balance == 0) revert NoBalance();

        uint256 length = beneficiaries.length;
        for (uint256 i = 0; i < length; ++i) {
            address beneficiary = beneficiaries[i];
            uint256 amount = (balance * shares[beneficiary]) / TOTAL_SHARES;
            if (amount > 0) {
                SafeTransferLib.safeTransfer(token, beneficiary, amount);
                emit TokenReleased(token, beneficiary, amount);
            }
        }
    }

    /*//////////////////////////////////////////////////////////////
                              VIEW FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /// @notice Get all beneficiaries
    function getBeneficiaries() external view returns (address[] memory) {
        return beneficiaries;
    }

    /// @notice Get shares for a specific beneficiary
    function getShares(address beneficiary) external view returns (uint256) {
        return shares[beneficiary];
    }

    /// @notice Check if the deadline has passed
    function isExpired() external view returns (bool) {
        return block.timestamp > deadline;
    }

    /// @notice Get time remaining until deadline (0 if expired)
    function timeRemaining() external view returns (uint256) {
        if (block.timestamp >= deadline) return 0;
        return deadline - block.timestamp;
    }

    /*//////////////////////////////////////////////////////////////
                             RECEIVE ETH
    //////////////////////////////////////////////////////////////*/

    receive() external payable {
        emit ETHDeposited(msg.sender, msg.value);
    }

    /*//////////////////////////////////////////////////////////////
                           INTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    function _setBeneficiaries(
        address[] memory _beneficiaries,
        uint256[] memory _shares
    ) internal {
        if (_beneficiaries.length != _shares.length) revert SharesMismatch();

        // Clear old beneficiaries
        uint256 oldLength = beneficiaries.length;
        for (uint256 i = 0; i < oldLength; ++i) {
            shares[beneficiaries[i]] = 0;
        }
        delete beneficiaries;

        // Set new beneficiaries
        uint256 totalShares = 0;
        uint256 length = _beneficiaries.length;
        for (uint256 i = 0; i < length; ++i) {
            if (_beneficiaries[i] == address(0)) revert ZeroAddress();
            if (_shares[i] == 0) revert ZeroShares();
            
            beneficiaries.push(_beneficiaries[i]);
            shares[_beneficiaries[i]] = _shares[i];
            totalShares += _shares[i];
        }

        if (totalShares != TOTAL_SHARES) revert SharesMismatch();

        emit BeneficiariesUpdated(_beneficiaries, _shares);
    }
}
