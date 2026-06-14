// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title Revocable Cliff Vesting
/// @notice Linear vesting with a cliff where one issuer creates grants and may
///         revoke them later.
contract CliffVesting {
    /// @notice Schedule and claim state of one grant.
    struct Grant {
        address beneficiary;
        uint128 total;
        uint128 claimed;
        uint64 start;
        uint64 cliff;
        uint64 duration;
        bool revoked;
    }

    /// @notice Account allowed to create and revoke grants.
    address public issuer;
    /// @notice Grants created so far; also the id of the next grant.
    uint256 public grantCount;
    /// @notice Default delay before vesting starts.
    uint64 public cliffDuration;
    /// @notice Default seconds from grant start to full vesting.
    uint64 public vestingDuration;

    mapping(uint256 => Grant) private _grants;

    event GrantCreated(uint256 indexed id, address indexed beneficiary, uint256 amount);
    event IssuerChanged(address indexed previousIssuer, address indexed newIssuer);

    error NotIssuer(address caller);
    error ZeroAddress();
    error ZeroAmount();
    error AmountTooLarge(uint256 amount);
    error UnknownGrant(uint256 id);

    modifier onlyIssuer() {
        if (msg.sender != issuer) revert NotIssuer(msg.sender);
        _;
    }

    constructor(address issuer_, uint64 cliffDuration_, uint64 vestingDuration_) {
        if (issuer_ == address(0)) revert ZeroAddress();
        issuer = issuer_;
        cliffDuration = cliffDuration_;
        vestingDuration = vestingDuration_;
        emit IssuerChanged(address(0), issuer_);
    }

    /// @notice Create a grant for `beneficiary` on the default schedule.
    function grant(address beneficiary, uint256 amount) external onlyIssuer returns (uint256 id) {
        if (beneficiary == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (amount > type(uint128).max) revert AmountTooLarge(amount);
        id = grantCount++;
        _grants[id] = Grant(beneficiary, uint128(amount), 0, uint64(block.timestamp), cliffDuration, vestingDuration, false);
        emit GrantCreated(id, beneficiary, amount);
    }

    /// @notice Full record of a grant.
    function getGrant(uint256 id) external view returns (Grant memory) {
        Grant memory g = _grants[id];
        if (g.beneficiary == address(0)) revert UnknownGrant(id);
        return g;
    }
}
