// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

abstract contract Modifiers {
    uint256 public liquidityPool;
    address public daoAddress;

    mapping(address => bool) public isMember;
    mapping(address => bool) public blockedUsers;

    uint256 private constant RATE_LIMIT_WINDOW = 1 minutes;
    mapping(address => uint256) private _lastCall;

    modifier onlyMember() {
        require(isMember[msg.sender], "Modifiers: not a member");
        require(!blockedUsers[msg.sender], "Modifiers: account blocked");
        _;
    }

    modifier onlyGovernance() {
        require(msg.sender == daoAddress, "Modifiers: not governance");
        _;
    }

    modifier notLessThanTen(uint256 _amount) {
        require(_amount >= 10, "Modifiers: amount < 10");
        _;
    }

    modifier sufficientLiquidity(uint256 _amount) {
        require(liquidityPool >= _amount, "Modifiers: insufficient liquidity");
        _;
    }

    modifier rateLimit() {
        require(block.timestamp >= _lastCall[msg.sender] + RATE_LIMIT_WINDOW, "Modifiers: rate limit exceeded");
        _lastCall[msg.sender] = block.timestamp;
        _;
    }
}
