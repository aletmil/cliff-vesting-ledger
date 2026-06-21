// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title Revocable Cliff Vesting
/// @notice Linear vesting with a cliff where one issuer creates grants and may
///         revoke them, reclaiming the unvested remainder.
/// @dev Pure accounting ledger: the contract records vested and claimed units
///      but never moves tokens. A payout layer settles against {claimable}.
contract CliffVesting {
    /// @notice Schedule and claim state of one grant.
    /// @dev Packed into two storage slots: beneficiary plus the two amounts,
    ///      then the three timestamps and the revoked flag.
    struct Grant {
        address beneficiary;
        uint128 total;
        uint128 claimed;
        uint64 start;
        uint64 cliff;
        uint64 duration;
        bool revoked;
    }

    /// @notice Account allowed to create, revoke and reschedule grants.
    address public issuer;
    /// @notice Grants created so far; also the id of the next grant.
    uint256 public grantCount;
    /// @notice Default delay between grant creation and the start of vesting.
    uint64 public cliffDuration;
    /// @notice Default seconds from grant start to full vesting.
    uint64 public vestingDuration;

    mapping(uint256 => Grant) private _grants;
    mapping(address => uint256[]) private _grantIds;

    /// @notice Emitted for every grant created, single or batched.
    event GrantCreated(
        uint256 indexed id,
        address indexed beneficiary,
        uint256 amount,
        uint64 start,
        uint64 cliff,
        uint64 duration
    );
    /// @notice Emitted when a beneficiary claims vested units.
    event Claimed(uint256 indexed id, address indexed beneficiary, uint256 amount);
    /// @notice Emitted when the issuer revokes a grant.
    event Revoked(uint256 indexed id, address indexed beneficiary, uint256 unvested);
    /// @notice Emitted when the issuer role moves to a new account.
    event IssuerChanged(address indexed previousIssuer, address indexed newIssuer);
    /// @notice Emitted when the default schedule changes for future grants.
    event ScheduleChanged(uint64 cliffDuration, uint64 vestingDuration);

    error NotIssuer(address caller);
    error ZeroAddress();
    error ZeroAmount();
    error ZeroDuration();
    error AmountTooLarge(uint256 amount);
    error CliffAfterEnd(uint64 cliff, uint64 duration);
    error UnknownGrant(uint256 id);
    error NotBeneficiary(address caller, uint256 id);
    error GrantAlreadyRevoked(uint256 id);
    error NothingToClaim(uint256 id);
    error LengthMismatch(uint256 beneficiaries, uint256 amounts);

    modifier onlyIssuer() {
        if (msg.sender != issuer) revert NotIssuer(msg.sender);
        _;
    }

    /// @param issuer_ Account that may create and revoke grants.
    /// @param cliffDuration_ Seconds before any part of a grant vests.
    /// @param vestingDuration_ Seconds from grant start to full vesting.
    constructor(address issuer_, uint64 cliffDuration_, uint64 vestingDuration_) {
        if (issuer_ == address(0)) revert ZeroAddress();
        _checkSchedule(cliffDuration_, vestingDuration_);
        issuer = issuer_;
        cliffDuration = cliffDuration_;
        vestingDuration = vestingDuration_;
        emit IssuerChanged(address(0), issuer_);
        emit ScheduleChanged(cliffDuration_, vestingDuration_);
    }

    /// @notice Create a grant for `beneficiary` using the default schedule.
    /// @param beneficiary Account that may claim the vested part.
    /// @param amount Units granted in total, before any revocation.
    /// @return id Identifier used by every other entry point.
    function grant(address beneficiary, uint256 amount) external onlyIssuer returns (uint256 id) {
        id = _createGrant(beneficiary, amount);
    }

    /// @notice Create several grants in one transaction.
    /// @dev Both arrays must have the same length; ids are returned in order.
    function grantMany(address[] calldata beneficiaries, uint256[] calldata amounts)
        external
        onlyIssuer
        returns (uint256[] memory ids)
    {
        uint256 count = beneficiaries.length;
        if (count != amounts.length) revert LengthMismatch(count, amounts.length);
        ids = new uint256[](count);
        for (uint256 i = 0; i < count; ++i) {
            ids[i] = _createGrant(beneficiaries[i], amounts[i]);
        }
    }

    /// @notice Revoke a grant and release the unvested remainder to the issuer.
    /// @dev The grant is frozen at its vested amount; the beneficiary keeps the
    ///      right to claim that amount.
    /// @return unvested Units that never vested and are no longer claimable.
    function revoke(uint256 id) external onlyIssuer returns (uint256 unvested) {
        Grant storage g = _requireGrant(id);
        if (g.revoked) revert GrantAlreadyRevoked(id);
        uint256 vested = _vested(g);
        unvested = uint256(g.total) - vested;
        g.total = uint128(vested);
        g.revoked = true;
        emit Revoked(id, g.beneficiary, unvested);
    }

    /// @notice Claim every unit vested so far on a grant.
    function claim(uint256 id) external returns (uint256 amount) {
        amount = _claim(id, msg.sender);
    }

    /// @notice Claim several grants at once; ids must all belong to the caller.
    function claimMany(uint256[] calldata ids) external returns (uint256 total) {
        for (uint256 i = 0; i < ids.length; ++i) {
            total += _claim(ids[i], msg.sender);
        }
    }

    /// @notice Units vested on `id` at the current block timestamp.
    function vestedAmount(uint256 id) public view returns (uint256) {
        return _vested(_requireGrant(id));
    }

    /// @notice Units a beneficiary can claim right now on `id`.
    function claimable(uint256 id) public view returns (uint256) {
        return _claimable(_requireGrant(id));
    }

    /// @notice Full record of a grant, including the revoked flag.
    function getGrant(uint256 id) external view returns (Grant memory) {
        return _requireGrant(id);
    }

    /// @notice Ids of every grant ever created for `beneficiary`.
    function grantsOf(address beneficiary) external view returns (uint256[] memory ids) {
        ids = _grantIds[beneficiary];
    }

    /// @notice Default schedule applied to new grants.
    function schedule() external view returns (uint64 cliff, uint64 duration) {
        return (cliffDuration, vestingDuration);
    }

    /// @notice Sum of the unclaimed totals of the given grants.
    /// @dev Read-only helper for dashboards; callers supply the ids.
    function outstanding(uint256[] calldata ids) external view returns (uint256 total) {
        for (uint256 i = 0; i < ids.length; ++i) {
            Grant storage g = _grants[ids[i]];
            if (g.beneficiary != address(0)) {
                total += uint256(g.total) - g.claimed;
            }
        }
    }

    /// @notice Hand the issuer role to another account.
    function setIssuer(address newIssuer) external onlyIssuer {
        if (newIssuer == address(0)) revert ZeroAddress();
        emit IssuerChanged(issuer, newIssuer);
        issuer = newIssuer;
    }

    /// @notice Change the default schedule for grants created from now on.
    function setSchedule(uint64 cliffDuration_, uint64 vestingDuration_) external onlyIssuer {
        _checkSchedule(cliffDuration_, vestingDuration_);
        cliffDuration = cliffDuration_;
        vestingDuration = vestingDuration_;
        emit ScheduleChanged(cliffDuration_, vestingDuration_);
    }

    function _createGrant(address beneficiary, uint256 amount) private returns (uint256 id) {
        if (beneficiary == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (amount > type(uint128).max) revert AmountTooLarge(amount);
        id = grantCount;
        grantCount = id + 1;
        uint64 start = uint64(block.timestamp);
        _grants[id] = Grant({
            beneficiary: beneficiary,
            total: uint128(amount),
            claimed: 0,
            start: start,
            cliff: cliffDuration,
            duration: vestingDuration,
            revoked: false
        });
        _grantIds[beneficiary].push(id);
        emit GrantCreated(id, beneficiary, amount, start, cliffDuration, vestingDuration);
    }

    function _claim(uint256 id, address caller) private returns (uint256 amount) {
        Grant storage g = _requireGrant(id);
        if (caller != g.beneficiary) revert NotBeneficiary(caller, id);
        amount = _claimable(g);
        if (amount == 0) revert NothingToClaim(id);
        g.claimed = uint128(uint256(g.claimed) + amount);
        emit Claimed(id, caller, amount);
    }

    function _vested(Grant storage g) private view returns (uint256) {
        if (g.revoked) return g.total;
        uint256 elapsed = block.timestamp - uint256(g.start);
        if (elapsed < uint256(g.cliff)) return 0;
        if (elapsed >= uint256(g.duration)) return g.total;
        return (uint256(g.total) * elapsed) / uint256(g.duration);
    }

    function _claimable(Grant storage g) private view returns (uint256) {
        return _vested(g) - g.claimed;
    }

    function _requireGrant(uint256 id) private view returns (Grant storage g) {
        g = _grants[id];
        if (g.beneficiary == address(0)) revert UnknownGrant(id);
    }

    function _checkSchedule(uint64 cliffDuration_, uint64 vestingDuration_) private pure {
        if (vestingDuration_ == 0) revert ZeroDuration();
        if (cliffDuration_ > vestingDuration_) revert CliffAfterEnd(cliffDuration_, vestingDuration_);
    }
}
