// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.33;

import "./MarketplaceBaseTest.sol";
import "./mocks/StandardERC20WithPermit.sol";
import {IERC20} from "@openzeppelin/interfaces/IERC20.sol";
import {IERC721} from "@openzeppelin/interfaces/IERC721.sol";
import {IERC20Permit} from "@openzeppelin/token/ERC20/extensions/IERC20Permit.sol";

contract MarketplaceHappyPathTest is MarketplaceBaseTest {
    StandardERC20WithPermit public erc20Permit;

    function setUp() public override {
        super.setUp();
        erc20Permit = new StandardERC20WithPermit();
        erc20Permit.mint(taker, AMOUNT * 2);
    }

    /// @notice EOA maker, open order (taker = 0), without permit
    function test_Fill_OpenOrder_WithoutPermit() public {
        uint256 deadline = block.timestamp + 1 days;
        IMarketplace.Order memory order = IMarketplace.Order({
            maker: maker,
            taker: address(0), // open order
            nft: address(erc721),
            tokenId: TOKEN_ID,
            paymentToken: address(erc20),
            amount: AMOUNT,
            minReceive: MIN_RECEIVE,
            nonce: NONCE,
            deadline: deadline
        });

        // create eip-712 signature
        (bytes32 digest, bytes memory makerSignature) = _signOrder(
            marketplace,
            order,
            makerPrivateKey
        );

        // taker approves marketplace
        _approveERC20(erc20, address(marketplace), taker, AMOUNT);

        uint256 makerBalanceBefore = erc20.balanceOf(maker);

        // taker executes fill
        vm.prank(taker);
        vm.expectEmit(true, true, true, true);
        emit Marketplace.OrderFilled(
            digest,
            maker,
            address(0), // order.taker
            address(erc721),
            TOKEN_ID,
            address(erc20),
            AMOUNT, // netReceived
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

    /// @notice EOA maker, restricted order (taker = specific address), without permit
    function test_Fill_RestrictedOrder_WithoutPermit() public {
        uint256 deadline = block.timestamp + 1 days;
        IMarketplace.Order memory order = IMarketplace.Order({
            maker: maker,
            taker: taker, // restricted to specific taker
            nft: address(erc721),
            tokenId: TOKEN_ID,
            paymentToken: address(erc20),
            amount: AMOUNT,
            minReceive: MIN_RECEIVE,
            nonce: NONCE,
            deadline: deadline
        });

        (bytes32 digest, bytes memory makerSignature) = _signOrder(
            marketplace,
            order,
            makerPrivateKey
        );

        _approveERC20(erc20, address(marketplace), taker, AMOUNT);

        uint256 makerBalanceBefore = erc20.balanceOf(maker);

        vm.prank(taker);
        vm.expectEmit(true, true, true, true);
        emit Marketplace.OrderFilled(
            digest,
            maker,
            taker, // order.taker
            address(erc721),
            TOKEN_ID,
            address(erc20),
            AMOUNT, // netReceived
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

    /// @notice EOA maker, recipient = address(0)
    function test_Fill_RecipientZero() public {
        uint256 deadline = block.timestamp + 1 days;
        IMarketplace.Order memory order = IMarketplace.Order({
            maker: maker,
            taker: address(0),
            nft: address(erc721),
            tokenId: TOKEN_ID,
            paymentToken: address(erc20),
            amount: AMOUNT,
            minReceive: MIN_RECEIVE,
            nonce: NONCE,
            deadline: deadline
        });

        (bytes32 digest, bytes memory makerSignature) = _signOrder(
            marketplace,
            order,
            makerPrivateKey
        );

        _approveERC20(erc20, address(marketplace), taker, AMOUNT);

        vm.prank(taker);
        vm.expectEmit(true, true, true, true);
        emit Marketplace.OrderFilled(
            digest,
            maker,
            address(0), // order.taker
            address(erc721),
            TOKEN_ID,
            address(erc20),
            AMOUNT, // netReceived
            taker
        );
        marketplace.fill(
            order,
            makerSignature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            address(0)
        );

        // assert
        assertEq(erc721.ownerOf(TOKEN_ID), taker);
        assertTrue(marketplace.nonceUsedOrCanceled(maker, NONCE));
    }

    /// @notice EOA maker, with permit (ERC20Permit)
    function test_Fill_WithPermit() public {
        uint256 deadline = block.timestamp + 1 days;
        uint256 permitDeadline = block.timestamp + 1 days;

        IMarketplace.Order memory order = IMarketplace.Order({
            maker: maker,
            taker: address(0),
            nft: address(erc721),
            tokenId: TOKEN_ID,
            paymentToken: address(erc20Permit),
            amount: AMOUNT,
            minReceive: MIN_RECEIVE,
            nonce: NONCE,
            deadline: deadline
        });

        (bytes32 digest, bytes memory makerSignature) = _signOrder(
            marketplace,
            order,
            makerPrivateKey
        );

        // create permit signature
        bytes32 permitDigest = _getPermitDigest(
            address(erc20Permit),
            taker,
            address(marketplace),
            AMOUNT,
            permitDeadline
        );
        (uint8 permitV, bytes32 permitR, bytes32 permitS) = vm.sign(
            takerPrivateKey,
            permitDigest
        );

        IMarketplace.Permit memory permitData = IMarketplace.Permit({
            value: AMOUNT,
            deadline: permitDeadline,
            v: permitV,
            r: permitR,
            s: permitS
        });

        // taker should not have pre-approved
        uint256 allowanceBefore = erc20Permit.allowance(
            taker,
            address(marketplace)
        );
        assertEq(allowanceBefore, 0);

        uint256 makerBalanceBefore = erc20Permit.balanceOf(maker);

        // taker executes fill with permit
        vm.prank(taker);
        vm.expectEmit(true, true, true, true);
        emit Marketplace.OrderFilled(
            digest,
            maker,
            address(0), // order.taker
            address(erc721),
            TOKEN_ID,
            address(erc20Permit),
            AMOUNT, // netReceived
            recipient
        );
        marketplace.fill(order, makerSignature, permitData, recipient);

        // assert
        assertEq(erc721.ownerOf(TOKEN_ID), recipient);
        assertEq(erc20Permit.balanceOf(maker), makerBalanceBefore + AMOUNT);
        assertTrue(marketplace.nonceUsedOrCanceled(maker, NONCE));
    }

}
