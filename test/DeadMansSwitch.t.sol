// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test, console2} from "forge-std/Test.sol";
import {DeadMansSwitch} from "../src/DeadMansSwitch.sol";
import {MockERC20} from "./mocks/MockERC20.sol";

contract DeadMansSwitchTest is Test {
    DeadMansSwitch public dms;
    MockERC20 public token;
    
    address public owner = address(this);
    address public alice = makeAddr("alice");
    address public bob = makeAddr("bob");
    address public charlie = makeAddr("charlie");
    
    // Allow test contract to receive ETH
    receive() external payable {}
    
    uint256 constant TIMEOUT = 30 days;
    
    function setUp() public {
        address[] memory beneficiaries = new address[](2);
        beneficiaries[0] = alice;
        beneficiaries[1] = bob;
        
        uint256[] memory shares = new uint256[](2);
        shares[0] = 6000; // 60%
        shares[1] = 4000; // 40%
        
        dms = new DeadMansSwitch{value: 10 ether}(TIMEOUT, beneficiaries, shares);
        
        token = new MockERC20("Test Token", "TEST", 18);
        token.mint(address(dms), 1000e18);
    }
    
    /*//////////////////////////////////////////////////////////////
                            CONSTRUCTOR TESTS
    //////////////////////////////////////////////////////////////*/
    
    function test_Constructor() public view {
        assertEq(dms.owner(), owner);
        assertEq(dms.timeout(), TIMEOUT);
        assertEq(dms.deadline(), block.timestamp + TIMEOUT);
        assertFalse(dms.triggered());
        
        address[] memory beneficiaries = dms.getBeneficiaries();
        assertEq(beneficiaries.length, 2);
        assertEq(beneficiaries[0], alice);
        assertEq(beneficiaries[1], bob);
        
        assertEq(dms.shares(alice), 6000);
        assertEq(dms.shares(bob), 4000);
    }
    
    function test_Constructor_RevertInvalidTimeout() public {
        address[] memory beneficiaries = new address[](1);
        beneficiaries[0] = alice;
        uint256[] memory shares = new uint256[](1);
        shares[0] = 10000;
        
        vm.expectRevert(DeadMansSwitch.InvalidTimeout.selector);
        new DeadMansSwitch(1 hours, beneficiaries, shares);
    }
    
    function test_Constructor_RevertNoBeneficiaries() public {
        address[] memory beneficiaries = new address[](0);
        uint256[] memory shares = new uint256[](0);
        
        vm.expectRevert(DeadMansSwitch.NoBeneficiaries.selector);
        new DeadMansSwitch(TIMEOUT, beneficiaries, shares);
    }
    
    function test_Constructor_RevertSharesMismatch() public {
        address[] memory beneficiaries = new address[](2);
        beneficiaries[0] = alice;
        beneficiaries[1] = bob;
        uint256[] memory shares = new uint256[](1);
        shares[0] = 10000;
        
        vm.expectRevert(DeadMansSwitch.SharesMismatch.selector);
        new DeadMansSwitch(TIMEOUT, beneficiaries, shares);
    }
    
    function test_Constructor_RevertSharesNotTotal() public {
        address[] memory beneficiaries = new address[](2);
        beneficiaries[0] = alice;
        beneficiaries[1] = bob;
        uint256[] memory shares = new uint256[](2);
        shares[0] = 5000;
        shares[1] = 3000; // Only 80%, not 100%
        
        vm.expectRevert(DeadMansSwitch.SharesMismatch.selector);
        new DeadMansSwitch(TIMEOUT, beneficiaries, shares);
    }
    
    /*//////////////////////////////////////////////////////////////
                             CHECK IN TESTS
    //////////////////////////////////////////////////////////////*/
    
    function test_CheckIn() public {
        uint256 initialDeadline = dms.deadline();
        
        vm.warp(block.timestamp + 15 days);
        dms.checkIn();
        
        assertEq(dms.deadline(), block.timestamp + TIMEOUT);
        assertGt(dms.deadline(), initialDeadline);
    }
    
    function test_CheckIn_RevertNotOwner() public {
        vm.prank(alice);
        vm.expectRevert(DeadMansSwitch.NotOwner.selector);
        dms.checkIn();
    }
    
    function test_CheckIn_RevertAlreadyTriggered() public {
        vm.warp(block.timestamp + TIMEOUT + 1);
        dms.trigger();
        
        vm.expectRevert(DeadMansSwitch.AlreadyTriggered.selector);
        dms.checkIn();
    }
    
    /*//////////////////////////////////////////////////////////////
                           BENEFICIARY TESTS
    //////////////////////////////////////////////////////////////*/
    
    function test_SetBeneficiaries() public {
        address[] memory newBeneficiaries = new address[](3);
        newBeneficiaries[0] = alice;
        newBeneficiaries[1] = bob;
        newBeneficiaries[2] = charlie;
        
        uint256[] memory newShares = new uint256[](3);
        newShares[0] = 5000;
        newShares[1] = 3000;
        newShares[2] = 2000;
        
        dms.setBeneficiaries(newBeneficiaries, newShares);
        
        address[] memory beneficiaries = dms.getBeneficiaries();
        assertEq(beneficiaries.length, 3);
        assertEq(dms.shares(alice), 5000);
        assertEq(dms.shares(bob), 3000);
        assertEq(dms.shares(charlie), 2000);
    }
    
    function test_SetBeneficiaries_RevertNotOwner() public {
        address[] memory beneficiaries = new address[](1);
        beneficiaries[0] = alice;
        uint256[] memory shares = new uint256[](1);
        shares[0] = 10000;
        
        vm.prank(alice);
        vm.expectRevert(DeadMansSwitch.NotOwner.selector);
        dms.setBeneficiaries(beneficiaries, shares);
    }
    
    function test_SetBeneficiaries_RevertZeroAddress() public {
        address[] memory beneficiaries = new address[](1);
        beneficiaries[0] = address(0);
        uint256[] memory shares = new uint256[](1);
        shares[0] = 10000;
        
        vm.expectRevert(DeadMansSwitch.ZeroAddress.selector);
        dms.setBeneficiaries(beneficiaries, shares);
    }
    
    function test_SetBeneficiaries_RevertZeroShares() public {
        address[] memory beneficiaries = new address[](2);
        beneficiaries[0] = alice;
        beneficiaries[1] = bob;
        uint256[] memory shares = new uint256[](2);
        shares[0] = 10000;
        shares[1] = 0;
        
        vm.expectRevert(DeadMansSwitch.ZeroShares.selector);
        dms.setBeneficiaries(beneficiaries, shares);
    }
    
    /*//////////////////////////////////////////////////////////////
                             TIMEOUT TESTS
    //////////////////////////////////////////////////////////////*/
    
    function test_SetTimeout() public {
        uint256 oldTimeout = dms.timeout();
        uint256 newTimeout = 60 days;
        
        dms.setTimeout(newTimeout);
        
        assertEq(dms.timeout(), newTimeout);
        assertGt(dms.timeout(), oldTimeout);
    }
    
    function test_SetTimeout_RevertInvalidTimeout() public {
        vm.expectRevert(DeadMansSwitch.InvalidTimeout.selector);
        dms.setTimeout(12 hours);
    }
    
    /*//////////////////////////////////////////////////////////////
                            OWNERSHIP TESTS
    //////////////////////////////////////////////////////////////*/
    
    function test_TransferOwnership() public {
        dms.transferOwnership(alice);
        assertEq(dms.owner(), alice);
        
        // New owner can check in
        vm.prank(alice);
        dms.checkIn();
    }
    
    function test_TransferOwnership_RevertZeroAddress() public {
        vm.expectRevert(DeadMansSwitch.ZeroAddress.selector);
        dms.transferOwnership(address(0));
    }
    
    /*//////////////////////////////////////////////////////////////
                            WITHDRAW TESTS
    //////////////////////////////////////////////////////////////*/
    
    function test_WithdrawETH() public {
        uint256 ownerBalanceBefore = owner.balance;
        uint256 contractBalanceBefore = address(dms).balance;
        
        dms.withdrawETH(5 ether);
        
        assertEq(owner.balance, ownerBalanceBefore + 5 ether);
        assertEq(address(dms).balance, contractBalanceBefore - 5 ether);
    }
    
    function test_WithdrawETH_RevertNoBalance() public {
        vm.expectRevert(DeadMansSwitch.NoBalance.selector);
        dms.withdrawETH(100 ether);
    }
    
    function test_WithdrawToken() public {
        uint256 ownerBalanceBefore = token.balanceOf(owner);
        
        dms.withdrawToken(address(token), 500e18);
        
        assertEq(token.balanceOf(owner), ownerBalanceBefore + 500e18);
        assertEq(token.balanceOf(address(dms)), 500e18);
    }
    
    /*//////////////////////////////////////////////////////////////
                             TRIGGER TESTS
    //////////////////////////////////////////////////////////////*/
    
    function test_Trigger() public {
        vm.warp(block.timestamp + TIMEOUT + 1);
        
        vm.prank(alice);
        dms.trigger();
        
        assertTrue(dms.triggered());
    }
    
    function test_Trigger_RevertStillAlive() public {
        vm.warp(block.timestamp + TIMEOUT - 1);
        
        vm.prank(alice);
        vm.expectRevert(DeadMansSwitch.StillAlive.selector);
        dms.trigger();
    }
    
    function test_Trigger_RevertAlreadyTriggered() public {
        vm.warp(block.timestamp + TIMEOUT + 1);
        dms.trigger();
        
        vm.expectRevert(DeadMansSwitch.AlreadyTriggered.selector);
        dms.trigger();
    }
    
    /*//////////////////////////////////////////////////////////////
                             RELEASE TESTS
    //////////////////////////////////////////////////////////////*/
    
    function test_ReleaseETH() public {
        vm.warp(block.timestamp + TIMEOUT + 1);
        dms.trigger();
        
        uint256 aliceBalanceBefore = alice.balance;
        uint256 bobBalanceBefore = bob.balance;
        
        dms.releaseETH();
        
        // Alice gets 60% of 10 ETH = 6 ETH
        assertEq(alice.balance, aliceBalanceBefore + 6 ether);
        // Bob gets 40% of 10 ETH = 4 ETH
        assertEq(bob.balance, bobBalanceBefore + 4 ether);
    }
    
    function test_ReleaseETH_RevertStillAlive() public {
        vm.expectRevert(DeadMansSwitch.StillAlive.selector);
        dms.releaseETH();
    }
    
    function test_ReleaseToken() public {
        vm.warp(block.timestamp + TIMEOUT + 1);
        dms.trigger();
        
        dms.releaseToken(address(token));
        
        // Alice gets 60% of 1000 tokens = 600 tokens
        assertEq(token.balanceOf(alice), 600e18);
        // Bob gets 40% of 1000 tokens = 400 tokens
        assertEq(token.balanceOf(bob), 400e18);
    }
    
    function test_ReleaseToken_RevertNoBalance() public {
        vm.warp(block.timestamp + TIMEOUT + 1);
        dms.trigger();
        
        MockERC20 otherToken = new MockERC20("Other", "OTH", 18);
        
        vm.expectRevert(DeadMansSwitch.NoBalance.selector);
        dms.releaseToken(address(otherToken));
    }
    
    /*//////////////////////////////////////////////////////////////
                              VIEW TESTS
    //////////////////////////////////////////////////////////////*/
    
    function test_IsExpired() public {
        assertFalse(dms.isExpired());
        
        vm.warp(block.timestamp + TIMEOUT + 1);
        assertTrue(dms.isExpired());
    }
    
    function test_TimeRemaining() public {
        assertEq(dms.timeRemaining(), TIMEOUT);
        
        vm.warp(block.timestamp + 10 days);
        assertEq(dms.timeRemaining(), 20 days);
        
        vm.warp(block.timestamp + 25 days);
        assertEq(dms.timeRemaining(), 0);
    }
    
    /*//////////////////////////////////////////////////////////////
                              RECEIVE TESTS
    //////////////////////////////////////////////////////////////*/
    
    function test_ReceiveETH() public {
        uint256 balanceBefore = address(dms).balance;
        
        (bool success,) = address(dms).call{value: 1 ether}("");
        assertTrue(success);
        
        assertEq(address(dms).balance, balanceBefore + 1 ether);
    }
    
    /*//////////////////////////////////////////////////////////////
                              FUZZ TESTS
    //////////////////////////////////////////////////////////////*/
    
    function testFuzz_CheckInExtendsDeadline(uint256 warpTime) public {
        warpTime = bound(warpTime, 0, TIMEOUT - 1);
        
        vm.warp(block.timestamp + warpTime);
        dms.checkIn();
        
        assertEq(dms.deadline(), block.timestamp + TIMEOUT);
    }
    
    function testFuzz_ShareDistribution(uint256 share1) public {
        share1 = bound(share1, 1, 9999);
        uint256 share2 = 10000 - share1;
        
        address[] memory beneficiaries = new address[](2);
        beneficiaries[0] = alice;
        beneficiaries[1] = bob;
        
        uint256[] memory shares = new uint256[](2);
        shares[0] = share1;
        shares[1] = share2;
        
        DeadMansSwitch newDms = new DeadMansSwitch{value: 10 ether}(TIMEOUT, beneficiaries, shares);
        
        vm.warp(block.timestamp + TIMEOUT + 1);
        newDms.trigger();
        
        uint256 aliceBalanceBefore = alice.balance;
        uint256 bobBalanceBefore = bob.balance;
        
        newDms.releaseETH();
        
        // Verify distribution matches shares
        uint256 aliceReceived = alice.balance - aliceBalanceBefore;
        uint256 bobReceived = bob.balance - bobBalanceBefore;
        
        assertEq(aliceReceived, (10 ether * share1) / 10000);
        assertEq(bobReceived, (10 ether * share2) / 10000);
    }
}
