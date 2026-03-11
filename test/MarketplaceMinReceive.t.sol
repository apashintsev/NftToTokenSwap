// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.33;

import "forge-std/Test.sol";
import "../src/Marketplace.sol";
import "../src/IMarketplace.sol";
import "./mocks/StandardERC20.sol";
import "./mocks/FeeOnTransferERC20.sol";
import "./mocks/StandardERC721.sol";
import "./MarketplaceBaseTest.sol";
import "./mocks/FeeOnTransferERC20.sol";
import {IERC20} from "@openzeppelin/interfaces/IERC20.sol";

contract MarketplaceMinReceiveTest is MarketplaceBaseTest {
    FeeOnTransferERC20 public feeToken;

    function setUp() public override {
        super.setUp();
        feeToken = new FeeOnTransferERC20();
        feeToken.mint(taker, AMOUNT * 2);
    }

    /// @notice netReceived < minReceive, should revert
    function test_Fill_FeeOnTransfer_NetReceivedLessThanMinReceive() public {
        uint256 deadline = block.timestamp + 1 days;

        // expected netReceived after fee
        uint256 fee = (AMOUNT * feeToken.FEE_BASIS_POINTS()) /
            feeToken.BASIS_POINTS();
        uint256 expectedNetReceived = AMOUNT - fee;

        // higher than netReceived
        uint256 minReceive = AMOUNT;

        IMarketplace.Order memory order = _createOrder(
            maker,
            address(0),
            address(erc721),
            TOKEN_ID,
            address(feeToken),
            AMOUNT,
            minReceive,
            NONCE,
            deadline
        );

        // create eip-712 signature
        (, bytes memory makerSignature) = _signOrder(
            marketplace,
            order,
            makerPrivateKey
        );

        // taker approves marketplace
        _approveERC20(feeToken, address(marketplace), taker, AMOUNT);

        // fill should revert with MinReceiveNotMet
        vm.prank(taker);
        vm.expectRevert(
            abi.encodeWithSelector(
                Marketplace.MinReceiveNotMet.selector,
                minReceive,
                expectedNetReceived
            )
        );
        marketplace.fill(
            order,
            makerSignature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );
    }

    /// @notice netReceived >= minReceive, fill passes
    function test_Fill_FeeOnTransfer_NetReceivedGreaterThanMinReceive() public {
        uint256 deadline = block.timestamp + 1 days;

        // netReceived after fee
        uint256 fee = (AMOUNT * feeToken.FEE_BASIS_POINTS()) /
            feeToken.BASIS_POINTS();
        uint256 expectedNetReceived = AMOUNT - fee;

        // minReceive lower than netReceived
        uint256 minReceive = expectedNetReceived - 1;

        IMarketplace.Order memory order = _createOrder(
            maker,
            address(0),
            address(erc721),
            TOKEN_ID,
            address(feeToken),
            AMOUNT,
            minReceive,
            NONCE,
            deadline
        );

        (bytes32 digest, bytes memory makerSignature) = _signOrder(
            marketplace,
            order,
            makerPrivateKey
        );

        _approveERC20(feeToken, address(marketplace), taker, AMOUNT);

        uint256 makerBalanceBefore = feeToken.balanceOf(maker);

        // fill should pass
        vm.prank(taker);
        vm.expectEmit(true, true, true, true);
        emit Marketplace.OrderFilled(
            digest,
            maker,
            address(0),
            address(erc721),
            TOKEN_ID,
            address(feeToken),
            expectedNetReceived,
            recipient
        );
        marketplace.fill(
            order,
            makerSignature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );

        // assert
        uint256 actualNetReceived = feeToken.balanceOf(maker) -
            makerBalanceBefore;
        assertEq(actualNetReceived, expectedNetReceived);
        assertEq(erc721.ownerOf(TOKEN_ID), recipient);
        assertTrue(marketplace.nonceUsedOrCanceled(maker, NONCE));
    }
}
