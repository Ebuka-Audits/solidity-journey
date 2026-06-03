// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {LendingPool} from "../src/LendingPool.sol";
import {Modifiers} from "../src/Modifiers.sol";


contract LendingPoolTest is Test {
    
    Modifiers mods;
    LendingPool lendingPool;
    address daoAddress;
    address user1;
    address user2;
    address user3;

    uint256 constant INITIAL_INTEREST_RATE = 1000;
    uint256 constant INITIAL_LIQUIDITY = 10000;
    
    function setUp() public {
        
        daoAddress = makeAddr("dao");
        user1 = makeAddr("user1");
        user2 = makeAddr("user2");
        user3 = makeAddr("user3");
    
        lendingPool = new LendingPool(
        INITIAL_INTEREST_RATE,
        INITIAL_LIQUIDITY,            
        daoAddress
        );


        lendingPool.approveAddress(user1);
        lendingPool.approveAddress(user2);
        lendingPool.approveAddress(user3);

        vm.warp(block.timestamp + 1 days);

    }

     ///////////////////////////////////////////////////
    //////////////// HELPER FUNCTIONS ////////////
    ///////////////////////////////////////////////////

    function _setupDeposit(address _user, uint256 _amount) internal {
        vm.startPrank(_user);
        lendingPool.registerMember();
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.deposit(_amount);
        vm.warp(block.timestamp + 1 minutes + 1);
        vm.stopPrank();
    }

    function _setupDepositAndCollateral(address _user, uint256 _depositAmount, uint256 _collateralAmount) internal {
        vm.startPrank(_user);
        lendingPool.registerMember();
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.deposit(_depositAmount);
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.addColatteral(_collateralAmount);
        vm.warp(block.timestamp + 1 minutes + 1);
        vm.stopPrank();
    }


    ///////////////////////////////////////////////////
    //////////////// BORROW TEST FUNCTIONS ////////////
    ///////////////////////////////////////////////////

    function testBorrowSuccess() public {
        vm.startPrank(user1);

        lendingPool.registerMember();
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.deposit(100);
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.addColatteral(50);
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.borrow(25);
        vm.warp(block.timestamp + 1 minutes + 1);

        vm.stopPrank();
        (, uint256 borrowed,,,) = lendingPool.getUserData(user1);
        assertEq(borrowed, 25);
    }

    function testCannotBorrowWithoutSufficientCollateral() public {
        vm.startPrank(user2);
       
        lendingPool.registerMember();
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.deposit(100);
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.addColatteral(40);
        vm.warp(block.timestamp + 1 minutes + 1);
        vm.expectRevert("Insufficient Colaterral");
        lendingPool.borrow(50);
        vm.warp(block.timestamp + 1 minutes + 1);

        vm.stopPrank(); 
    }

    function testCannotBorrowWithoutSufficientLiquidity() public {
        vm.startPrank(user1);

        lendingPool.registerMember();
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.deposit(100000);
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.addColatteral(3000);
        vm.warp(block.timestamp + 1 minutes + 1);
        vm.store(
            address(lendingPool), 
            bytes32(uint256(2)), 
            bytes32(uint256(1000))
        );
        vm.expectRevert("Modifiers: insufficient liquidity");
        lendingPool.borrow(1500);

        vm.stopPrank();
    }

    function testCannotBorrowWithOutstandingLoan() public {
        vm.startPrank(user1);

        lendingPool.registerMember();
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.deposit(1000);
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.addColatteral(300);
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.borrow(150);
        vm.warp(block.timestamp + 1 minutes + 1);
        vm.expectRevert("Pay Outstanding Loan");
        lendingPool.borrow(25);

        vm.stopPrank();
    }


    //////////////////////////////////////////////////////////////////////////////////
    ///////////////////////////// LIQUUITATTION TESTS ////////////////////////////////
    //////////////////////////////////////////////////////////////////////////////////

    function testLiquidationSuccessful() public {
        vm.startPrank(user3);

        lendingPool.registerMember();
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.deposit(1000);
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.addColatteral(300);
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.borrow(150);
        vm.warp(block.timestamp + 90 days + 1);
        
        vm.stopPrank();
        
        vm.startPrank(user1);

        lendingPool.registerMember();
        lendingPool.liquidate(user3);

        vm.stopPrank();

    }

    function testLiquidationNotSuccessfulBeforeMaxLoanDuration() public {
        vm.startPrank(user3);

        lendingPool.registerMember();
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.deposit(1000);
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.addColatteral(300);
        vm.warp(block.timestamp + 1 minutes + 1);
        lendingPool.borrow(150);
        vm.warp(block.timestamp + 80 days);
        
        vm.stopPrank();
        
        vm.startPrank(user1);

        lendingPool.registerMember();
        vm.expectRevert("Loan still healthy");
        lendingPool.liquidate(user3);

        vm.stopPrank();

    }

    //////////////////////////////////////////////////////////////////////////////////
    ///////////////////////////// WITHDRAWAL TESTS ////////////////////////////////
    //////////////////////////////////////////////////////////////////////////////////

    function testWithdrawalSuccessful() public {
        _setupDeposit(user1, 100);
        (uint256 deposited,,,,) = lendingPool.getUserData(user1);
        assertEq(deposited, 100);        
        vm.startPrank(user1);
        lendingPool.withdraw(99);
        vm.stopPrank();
        (uint256 secondDeposited,,,,) = lendingPool.getUserData(user1);
        assertEq(secondDeposited, 1);
    }

    function testCannotWithdrawMoreThanDeposited() public {
         _setupDeposit(user1, 100);
         vm.startPrank(user1);
         vm.expectRevert("Insufficient Balance");
         lendingPool.withdraw(999);
         vm.stopPrank();
    }   

    ////////////////////////////////////////////////////////////////////////////////////////////////////////////////
    /////////////////////////////// REPAY FUNCTIONS ////////////////////////////////////////////////////////////////
    ////////////////////////////////////////////////////////////////////////////////////////////////////////////////

    function testFullRepaymentAfter90Days() public {
        _setupDepositAndCollateral(user2, 10000, 5000);
        vm.startPrank(user2);
        lendingPool.borrow(2500);
        vm.warp(block.timestamp + 90 days);
        lendingPool.repay(3250);
        vm.stopPrank();
        (, uint256 borrowed,,,) = lendingPool.getUserData(user2);
        assertEq(borrowed, 0);
    }

    function testExcessRepayment() public {
         _setupDepositAndCollateral(user2, 10000, 5000);
        vm.startPrank(user2);
        lendingPool.borrow(2500);
        vm.warp(block.timestamp + 90 days);
        lendingPool.repay(4000);
        vm.stopPrank();
        (, uint256 borrowed,,,) = lendingPool.getUserData(user2);
        (uint256 deposited ,,,,) = lendingPool.getUserData(user2);
        assertEq(borrowed, 0);
        assertEq(deposited, 1750);
        
    }
}
