// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

contract GovernanceToken is ERC20 {
    mapping(address => bool) public blacklisted;

    constructor() ERC20("Governance Token", "GOV") {
        _mint(msg.sender, 1_000_000 * 10 ** decimals());
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    function updateUserStatus(address user, bool status) external {
        blacklisted[user] = status;
    }

    function _update(address from, address to, uint256 value) internal override {
        if (from != address(0)) {
            require(!blacklisted[from], "Sender is blacklisted");
        }
        if (to != address(0)) {
            require(!blacklisted[to], "Recipient is blacklisted");
        }

        super._update(from, to, value);
    }
}

contract GroupStaking {
    GovernanceToken public immutable token;

    struct Group {
        uint256 id;
        uint256 totalAmount;
        address owner;
        address[] members;
        uint256[] weights;
        bool exists;
    }

    uint256 private nextGroupId = 1;
    mapping(uint256 => Group) private groups;
    mapping(uint256 => mapping(address => bool)) private groupMembership;

    constructor(address tokenAddress) {
        token = GovernanceToken(tokenAddress);
    }

    function createStakingGroup(address[] memory members, uint256[] memory weights)
        external
        returns (uint256)
    {
        require(members.length > 0, "Empty members list");
        require(
            members.length == weights.length,
            "Members and weights length mismatch"
        );

        uint256 totalWeight;
        for (uint256 i = 0; i < weights.length; i++) {
            totalWeight += weights[i];
        }
        require(totalWeight == 100, "Weights must sum to 100");

        uint256 groupId = nextGroupId;
        nextGroupId++;

        Group storage group = groups[groupId];
        group.id = groupId;
        group.owner = msg.sender;
        group.exists = true;

        for (uint256 i = 0; i < members.length; i++) {
            group.members.push(members[i]);
            group.weights.push(weights[i]);
            groupMembership[groupId][members[i]] = true;
        }

        return groupId;
    }

    function stakeToGroup(uint256 groupId, uint256 amount) external {
        Group storage group = groups[groupId];
        require(group.exists, "Group does not exist");
        require(token.transferFrom(msg.sender, address(this), amount), "Transfer failed");
        group.totalAmount += amount;
    }

    function withdrawFromGroup(uint256 groupId, uint256 amount) external {
        Group storage group = groups[groupId];
        require(group.exists, "Group does not exist");
        require(msg.sender == group.owner, "Not the group owner");
        require(group.totalAmount >= amount, "Insufficient group balance");

        group.totalAmount -= amount;

        uint256 distributed;
        uint256 memberCount = group.members.length;
        for (uint256 i = 0; i < memberCount; i++) {
            uint256 share = i == memberCount - 1
                ? amount - distributed
                : (amount * group.weights[i]) / 100;
            distributed += share;
            require(token.transfer(group.members[i], share), "Transfer failed");
        }
    }

    function getGroupInfo(uint256 groupId)
        external
        view
        returns (
            uint256 id,
            uint256 totalAmount,
            address[] memory members,
            uint256[] memory weights
        )
    {
        Group storage group = groups[groupId];
        require(group.exists, "Group does not exist");
        return (group.id, group.totalAmount, group.members, group.weights);
    }

    function isMemberOfGroup(uint256 groupId, address member) external view returns (bool) {
        return groupMembership[groupId][member];
    }
}
