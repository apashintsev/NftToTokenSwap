// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.33;

import "forge-std/Test.sol";
import "../src/Marketplace.sol";
import "../src/IMarketplace.sol";
import "./mocks/StandardERC20.sol";
import "./mocks/StandardERC721.sol";
import "./MarketplaceBaseTest.sol";
import {IERC20} from "@openzeppelin/interfaces/IERC20.sol";

contract MarketplaceNonceAndDeadlineTest is MarketplaceBaseTest {
    function setUp() public override {
        super.setUp();
    }

    /// @notice expired order should revert with OrderExpired
    function test_Fill_ExpiredOrder() public {
        uint256 deadline = block.timestamp + 1 days;
        IMarketplace.Order memory order = _createOrder(
            maker,
            address(0),
            address(erc721),
            TOKEN_ID,
            address(erc20),
            AMOUNT,
            MIN_RECEIVE,
            NONCE,
            deadline
        );

        (, bytes memory makerSignature) = _signOrder(
            marketplace,
            order,
            makerPrivateKey
        );

        _approveERC20(erc20, address(marketplace), taker, AMOUNT);

        // deadline + 1 second -> expired
        vm.warp(deadline + 1);

        // should revert with OrderExpired
        vm.prank(taker);
        vm.expectRevert(
            abi.encodeWithSelector(
                Marketplace.OrderExpired.selector,
                deadline,
                block.timestamp
            )
        );
        marketplace.fill(
            order,
            makerSignature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );
    }

    /// @notice order at exact deadline should pass
    function test_Fill_OrderAtExactDeadline() public {
        uint256 deadline = block.timestamp + 1 days;
        IMarketplace.Order memory order = _createOrder(
            maker,
            address(0),
            address(erc721),
            TOKEN_ID,
            address(erc20),
            AMOUNT,
            MIN_RECEIVE,
            NONCE,
            deadline
        );

        (bytes32 digest, bytes memory makerSignature) = _signOrder(
            marketplace,
            order,
            makerPrivateKey
        );

        _approveERC20(erc20, address(marketplace), taker, AMOUNT);

        vm.warp(deadline);

        uint256 makerBalanceBefore = erc20.balanceOf(maker);

        vm.prank(taker);
        vm.expectEmit(true, true, true, true);
        emit Marketplace.OrderFilled(
            digest,
            maker,
            address(0),
            address(erc721),
            TOKEN_ID,
            address(erc20),
            AMOUNT,
            recipient
        );
        marketplace.fill(
            order,
            makerSignature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );

        // assert
        assertEq(erc721.ownerOf(TOKEN_ID), recipient);
        assertEq(erc20.balanceOf(maker), makerBalanceBefore + AMOUNT);
        assertTrue(marketplace.nonceUsedOrCanceled(maker, NONCE));
    }

    /// @notice reusing same nonce after successful fill should revert
    function test_Fill_ReuseNonceAfterFill() public {
        uint256 deadline = block.timestamp + 1 days;
        IMarketplace.Order memory order = _createOrder(
            maker,
            address(0),
            address(erc721),
            TOKEN_ID,
            address(erc20),
            AMOUNT,
            MIN_RECEIVE,
            NONCE,
            deadline
        );

        (, bytes memory makerSignature) = _signOrder(
            marketplace,
            order,
            makerPrivateKey
        );

        _approveERC20(erc20, address(marketplace), taker, AMOUNT);

        vm.prank(taker);
        marketplace.fill(
            order,
            makerSignature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );

        // nonce is marked as used
        assertTrue(marketplace.nonceUsedOrCanceled(maker, NONCE));

        // mint new NFT for second try
        erc721.safeMint(maker, TOKEN_ID + 1);
        vm.prank(maker);
        erc721.setApprovalForAll(address(marketplace), true);

        // order with same nonce and different tokenId
        IMarketplace.Order memory secondOrder = _createOrder(
            maker,
            address(0),
            address(erc721),
            TOKEN_ID + 1,
            address(erc20),
            AMOUNT,
            MIN_RECEIVE,
            NONCE,
            deadline
        );

        (, bytes memory secondSignature) = _signOrder(
            marketplace,
            secondOrder,
            makerPrivateKey
        );

        _approveERC20(erc20, address(marketplace), taker, AMOUNT);

        vm.prank(taker);
        vm.expectRevert(
            abi.encodeWithSelector(
                Marketplace.NonceAlreadyUsedOrCanceled.selector,
                maker,
                NONCE
            )
        );
        marketplace.fill(
            secondOrder,
            secondSignature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );
    }

    /// @notice cancel then fill should revert
    function test_Fill_AfterCancel() public {
        uint256 deadline = block.timestamp + 1 days;
        IMarketplace.Order memory order = _createOrder(
            maker,
            address(0),
            address(erc721),
            TOKEN_ID,
            address(erc20),
            AMOUNT,
            MIN_RECEIVE,
            NONCE,
            deadline
        );

        (, bytes memory makerSignature) = _signOrder(
            marketplace,
            order,
            makerPrivateKey
        );

        _approveERC20(erc20, address(marketplace), taker, AMOUNT);

        vm.prank(maker);
        vm.expectEmit(true, false, false, false);
        emit Marketplace.OrderCanceled(maker, NONCE);
        marketplace.cancel(NONCE);

        assertTrue(marketplace.nonceUsedOrCanceled(maker, NONCE));

        vm.prank(taker);
        vm.expectRevert(
            abi.encodeWithSelector(
                Marketplace.NonceAlreadyUsedOrCanceled.selector,
                maker,
                NONCE
            )
        );
        marketplace.fill(
            order,
            makerSignature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );
    }

    /// @notice cancel twice should revert on second cancel
    function test_Cancel_Twice() public {
        uint256 nonce = NONCE;

        // first cancel should succeed
        vm.prank(maker);
        vm.expectEmit(true, false, false, false);
        emit Marketplace.OrderCanceled(maker, nonce);
        marketplace.cancel(nonce);

        assertTrue(marketplace.nonceUsedOrCanceled(maker, nonce));

        // second cancel should revert
        vm.prank(maker);
        vm.expectRevert(
            abi.encodeWithSelector(
                Marketplace.NonceAlreadyUsedOrCanceled.selector,
                maker,
                nonce
            )
        );
        marketplace.cancel(nonce);
    }
}
