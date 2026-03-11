// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.33;

import "forge-std/Test.sol";
import "../src/Marketplace.sol";
import "../src/IMarketplace.sol";
import "./mocks/StandardERC20.sol";
import "./mocks/StandardERC721.sol";
import "./MarketplaceBaseTest.sol";
import {IERC20} from "@openzeppelin/interfaces/IERC20.sol";

contract MarketplaceTakerRestrictionsTest is MarketplaceBaseTest {
    uint256 public alicePrivateKey = 1111111;
    uint256 public bobPrivateKey = 2222222;
    address public alice;
    address public bob;

    uint256 public aliceNonce = 1;
    uint256 public bobNonce = 2;

    function setUp() public override {
        super.setUp();

        alice = vm.addr(alicePrivateKey);
        bob = vm.addr(bobPrivateKey);

        // mint additional tokens
        erc20.mint(alice, AMOUNT * 2);
        erc20.mint(bob, AMOUNT * 2);
        erc721.safeMint(maker, TOKEN_ID + 1);
    }

    /// @notice restricted order: wrong taker should revert with InvalidTaker
    function test_Fill_RestrictedOrder_WrongTaker() public {
        uint256 deadline = block.timestamp + 1 days;
        uint256 nonce = 1;

        // create order restricted to alice
        IMarketplace.Order memory order = _createOrder(
            maker,
            alice, // restricted to alice
            address(erc721),
            TOKEN_ID,
            address(erc20),
            AMOUNT,
            MIN_RECEIVE,
            nonce,
            deadline
        );

        (, bytes memory makerSignature) = _signOrder(
            marketplace,
            order,
            makerPrivateKey
        );

        // bob approves marketplace
        _approveERC20(erc20, address(marketplace), bob, AMOUNT);

        // bob tries to fill order restricted to alice - should revert
        vm.prank(bob);
        vm.expectRevert(
            abi.encodeWithSelector(
                Marketplace.InvalidTaker.selector,
                alice,
                bob
            )
        );
        marketplace.fill(
            order,
            makerSignature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );
    }

    /// @notice open order: taker = 0, anyone can fill
    function test_Fill_OpenOrder_AnyoneCanFill() public {
        uint256 deadline = block.timestamp + 1 days;

        // first order for alice
        IMarketplace.Order memory aliceOrder = _createOrder(
            maker,
            address(0), // open order
            address(erc721),
            TOKEN_ID,
            address(erc20),
            AMOUNT,
            MIN_RECEIVE,
            aliceNonce,
            deadline
        );

        (bytes32 aliceDigest, bytes memory aliceSignature) = _signOrder(
            marketplace,
            aliceOrder,
            makerPrivateKey
        );

        // alice approves and fills
        _approveERC20(erc20, address(marketplace), alice, AMOUNT);
        uint256 makerBalanceBefore = erc20.balanceOf(maker);

        vm.prank(alice);
        vm.expectEmit(true, true, true, true);
        emit Marketplace.OrderFilled(
            aliceDigest,
            maker,
            address(0),
            address(erc721),
            TOKEN_ID,
            address(erc20),
            AMOUNT,
            recipient
        );
        marketplace.fill(
            aliceOrder,
            aliceSignature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );

        // assert alice's order was filled
        assertEq(erc721.ownerOf(TOKEN_ID), recipient);
        assertEq(erc20.balanceOf(maker), makerBalanceBefore + AMOUNT);
        assertTrue(marketplace.nonceUsedOrCanceled(maker, aliceNonce));

        // second order for bob (different nonce)
        IMarketplace.Order memory bobOrder = _createOrder(
            maker,
            address(0), // open order
            address(erc721),
            TOKEN_ID + 1,
            address(erc20),
            AMOUNT,
            MIN_RECEIVE,
            bobNonce,
            deadline
        );

        // create signature for bob order
        (bytes32 bobDigest, bytes memory bobSignature) = _signOrder(
            marketplace,
            bobOrder,
            makerPrivateKey
        );

        // bob approves and fills
        _approveERC20(erc20, address(marketplace), bob, AMOUNT);
        uint256 makerBalanceBeforeBob = erc20.balanceOf(maker);

        vm.prank(bob);
        vm.expectEmit(true, true, true, true);
        emit Marketplace.OrderFilled(
            bobDigest,
            maker,
            address(0),
            address(erc721),
            TOKEN_ID + 1,
            address(erc20),
            AMOUNT,
            recipient
        );
        marketplace.fill(
            bobOrder,
            bobSignature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );

        // assert
        assertEq(erc721.ownerOf(TOKEN_ID + 1), recipient);
        assertEq(erc20.balanceOf(maker), makerBalanceBeforeBob + AMOUNT);
        assertTrue(marketplace.nonceUsedOrCanceled(maker, bobNonce));
    }
}
