// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import "./ownable.sol";
import "./reentrancyguard.sol";
import "./modifiers.sol";

contract LendingPool is Ownable, ReentrancyGuard, Modifiers {

    uint256 interestRate;
    uint256 public constant MAX_LOAN_DURATION = 90 days;

    event Member(address _address);
    event Borrow(address _address, uint256 _amountBorrowed);
    event Deposit(address _address, uint256 _amountDeposited);
    event Repay(address _address, uint256 _amountPaid);
    event Withdraw(address _address, uint256 _amountWithdrawn);

    /**
     * @notice Deploys the LendingPool and forwards ownership to the deployer.
     * @param _interestRate   Initial rate in basis points (500-2000 = 5-20%).
     * @param _liquidutyPool  Seed liquidity amount (intentional legacy spelling).
     * @param _daoAddress     Address of the deployed LendingPoolDAO.
     */
    constructor(
        uint256 _interestRate,
        uint256 _liquidutyPool,
        address _daoAddress
    )
        Ownable()
    {
        require(_interestRate <= 2000 && _interestRate >= 500, "Unallowed Value");
        interestRate  = _interestRate;
        liquidityPool = _liquidutyPool;
        daoAddress    = _daoAddress;
    }

    struct Users {
        uint256 deposited;
        uint256 borrowed;
        uint256 colaterral;
        uint256 depositedAt;
        uint256 borrowedAtRate;
        uint256 borrowedAt;
    }

    mapping(address => Users) public addressToUsers;
    mapping(address => bool) public isAllowed;
    mapping(address => uint256) public blockedAt;

    function registerMember() external rateLimit {
        require(isAllowed[msg.sender],  "Not Approved");
        require(!isMember[msg.sender],  "Already A Member");
        isMember[msg.sender] = true;
        emit Member(msg.sender);
    }

    function deposit(uint256 _amount)
        external
        nonReentrant
        onlyMember
        notLessThanTen(_amount)
        rateLimit
    {
        Users storage user = addressToUsers[msg.sender];
        user.deposited += _amount;
        liquidityPool  += _amount;
        emit Deposit(msg.sender, _amount);
    }

    function calculateColaterral(uint256 _amountToBeBorrowed)
        private
        pure
        returns (uint256)
    {
        return _amountToBeBorrowed * 2;
    }

    function addColatteral(uint256 _amount)
        external
        nonReentrant
        onlyMember
        notLessThanTen(_amount)
    {
        Users storage user = addressToUsers[msg.sender];
        require(user.deposited >= _amount, "Insufficient Funds");
        user.deposited  -= _amount;
        user.colaterral += _amount;
    }

    function borrow(uint256 _amount)
        external
        nonReentrant
        onlyMember
        notLessThanTen(_amount)
        sufficientLiquidity(_amount)
        rateLimit
    {
        Users storage user = addressToUsers[msg.sender];
        require(user.borrowed == 0, "Pay Outstanding Loan");
        require(
            user.colaterral >= calculateColaterral(_amount),
            "Insufficient Colaterral"
        );
        user.borrowedAtRate = interestRate;
        user.borrowedAt     = block.timestamp;
        user.borrowed      += _amount;
        liquidityPool      -= _amount;
        emit Borrow(msg.sender, _amount);
    }

    function withdrawCollateral(uint256 _amount)
        external
        nonReentrant
        onlyMember
        notLessThanTen(_amount)
    {
        Users storage user = addressToUsers[msg.sender];
        require(user.borrowed   == 0,       "Pay Outstanding Debt");
        require(user.colaterral >= _amount, "Insufficient Funds");
        user.colaterral -= _amount;
        user.deposited  += _amount;
    }

    function repay(uint256 _amount)
    external
    nonReentrant
    onlyMember
    notLessThanTen(_amount)
{
    Users storage user = addressToUsers[msg.sender];
    require(user.borrowed > 0, "No Outstanding Debt");
    require(user.deposited >= _amount, "Insufficient funds to repay"); // ← ADD THIS
    user.deposited -= _amount; // ← ADD THIS

    uint256 timeElapsed   = block.timestamp - user.borrowedAt;
    uint256 monthsElapsed = timeElapsed / 30 days;
    require(monthsElapsed > 0, "A Month Must Elapse Before Repayment");

    uint256 interest = (user.borrowed * user.borrowedAtRate * monthsElapsed) / 10_000;
    require(_amount >= interest, "Minimum amount payable is interest");

    uint256 afterInterest = _amount - interest;
    liquidityPool += interest;

    if (afterInterest >= user.borrowed) {
        uint256 excess = afterInterest - user.borrowed;
        liquidityPool      += user.borrowed;
        if (excess > 0) addressToUsers[msg.sender].deposited += excess;
        user.borrowed       = 0;
        user.borrowedAt     = 0;
        user.borrowedAtRate = 0;
    } else {
        user.borrowed  -= afterInterest;
        liquidityPool  += afterInterest;
    }

    emit Repay(msg.sender, _amount);
}

    function withdraw(uint256 _amount)
        external
        nonReentrant
        onlyMember
        notLessThanTen(_amount)
        sufficientLiquidity(_amount)
        rateLimit
    {
        Users storage user = addressToUsers[msg.sender];
        require(user.deposited >= _amount, "Insufficient Balance");
        user.deposited -= _amount;
        liquidityPool  -= _amount;
        emit Withdraw(msg.sender, _amount);
    }

    function liquidate(address _user) external {
        Users storage user = addressToUsers[_user];
        require(user.borrowed > 0, "No debt");
        require(
            block.timestamp > user.borrowedAt + MAX_LOAN_DURATION,
            "Loan still healthy"
        );
        liquidityPool      += user.colaterral;
        user.colaterral     = 0;
        user.borrowed       = 0;
        user.borrowedAt     = 0;
        user.borrowedAtRate = 0;
    }

    function updateInterestRate(uint256 _newRate) external onlyGovernance {
        require(
            _newRate != interestRate && _newRate <= 2000 && _newRate >= 500,
            "Unallowed Value"
        );
        interestRate = _newRate;
    }

    function injectLiquidity(uint256 _amount) external nonReentrant onlyGovernance {
        require(_amount >= 100 && _amount <= 5_000_000, "Unallowed Value");
        liquidityPool += _amount;
    }

    function blockUser(address _address) external nonReentrant onlyOwner {
        require(!blockedUsers[_address], "User is already blocked");
        blockedUsers[_address] = true;
        blockedAt[_address]    = block.timestamp;
    }

    function unblockUser() external {
        require(blockedUsers[msg.sender],  "Not blocked");
        require(isMember[msg.sender],      "Not a member");
        require(block.timestamp - blockedAt[msg.sender] >= 3 days, "Too Early");
        blockedUsers[msg.sender] = false;
        blockedAt[msg.sender]    = 0;
    }

    function removeMember(address _address) external nonReentrant onlyGovernance {
        Users storage user = addressToUsers[_address];
        require(isMember[_address],      "Not A Member");
        require(user.borrowed   == 0,    "User has outstanding loan");
        require(user.deposited  == 0,    "User has Available Balance");
        require(user.colaterral == 0,    "User has outstanding collateral");
        isMember[_address]   = false;
        isAllowed[_address]  = false;
    }

    function approveAddress(address _address) external onlyOwner {
        isAllowed[_address] = true;
    }

    function getUserData(address _address) external view returns (
        uint256 deposited,
        uint256 borrowed,
        uint256 colaterral,
        uint256 borrowedAtRate,
        uint256 borrowedAt
    ) {
        Users storage user = addressToUsers[_address];
        return (
            user.deposited,
            user.borrowed,
            user.colaterral,
            user.borrowedAtRate,
            user.borrowedAt
        );
    }

    function getInterestRate() external view returns (uint256) {
        return interestRate;
    }
}