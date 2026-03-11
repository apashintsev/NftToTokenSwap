// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.33;

import "forge-std/Test.sol";
import "../src/Marketplace.sol";
import "../src/IMarketplace.sol";
import "./mocks/StandardERC20.sol";
import "./mocks/StandardERC721.sol";
import "./mocks/MockERC1271.sol";
import "./MarketplaceBaseTest.sol";
import {IERC20} from "@openzeppelin/interfaces/IERC20.sol";
import {IERC721} from "@openzeppelin/interfaces/IERC721.sol";

contract MarketplaceSignatureTest is MarketplaceBaseTest {
    MockERC1271 public mockERC1271Wallet;
    uint256 public wrongPrivateKey = 9999999;

    function setUp() public override {
        super.setUp();
        // deploy mock ERC-1271 wallet
        mockERC1271Wallet = new MockERC1271();
    }

    /// @notice invalid signature: order signed with wrong pk
    function test_Fill_InvalidSignature_WrongPrivateKey() public {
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

        // sign order with wrong pk
        (, bytes memory wrongSignature) = _signOrder(
            marketplace,
            order,
            wrongPrivateKey
        );

        vm.prank(maker);
        erc721.setApprovalForAll(address(marketplace), true);

        _approveERC20(erc20, address(marketplace), taker, AMOUNT);

        // should revert with InvalidSignature
        vm.prank(taker);
        vm.expectRevert(
            abi.encodeWithSelector(Marketplace.InvalidSignature.selector, maker)
        );
        marketplace.fill(
            order,
            wrongSignature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );
    }

    /// @notice invalid signature: order signed correctly but field changed
    function test_Fill_InvalidSignature_OrderFieldChanged() public {
        uint256 deadline = block.timestamp + 1 days;

        // create and sign original order
        IMarketplace.Order memory originalOrder = _createOrder(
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
        (, bytes memory signature) = _signOrder(
            marketplace,
            originalOrder,
            makerPrivateKey
        );

        // modify order (change amount)
        IMarketplace.Order memory modifiedOrder = _createOrder(
            maker,
            address(0),
            address(erc721),
            TOKEN_ID,
            address(erc20),
            AMOUNT + 1,
            MIN_RECEIVE,
            NONCE,
            deadline
        );

        vm.prank(maker);
        erc721.setApprovalForAll(address(marketplace), true);

        _approveERC20(erc20, address(marketplace), taker, AMOUNT + 1);

        // should revert with InvalidSignature because signature is not match modified order
        vm.prank(taker);
        vm.expectRevert(
            abi.encodeWithSelector(Marketplace.InvalidSignature.selector, maker)
        );
        marketplace.fill(
            modifiedOrder,
            signature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );
    }

    /// @notice invalid signature: order signed correctly but tokenId changed
    function test_Fill_InvalidSignature_TokenIdChanged() public {
        uint256 deadline = block.timestamp + 1 days;

        // create and sign original order
        IMarketplace.Order memory originalOrder = _createOrder(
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
        (, bytes memory signature) = _signOrder(
            marketplace,
            originalOrder,
            makerPrivateKey
        );

        // mint additional token
        erc721.safeMint(maker, TOKEN_ID + 1);

        // modify order (change tokenId)
        IMarketplace.Order memory modifiedOrder = _createOrder(
            maker,
            address(0),
            address(erc721),
            TOKEN_ID + 1, // changed tokenId
            address(erc20),
            AMOUNT,
            MIN_RECEIVE,
            NONCE,
            deadline
        );

        vm.prank(maker);
        erc721.setApprovalForAll(address(marketplace), true);

        _approveERC20(erc20, address(marketplace), taker, AMOUNT);

        // should revert with InvalidSignature
        vm.prank(taker);
        vm.expectRevert(
            abi.encodeWithSelector(Marketplace.InvalidSignature.selector, maker)
        );
        marketplace.fill(
            modifiedOrder,
            signature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );
    }

    /// @notice ERC-1271 maker: valid signature
    function test_Fill_ERC1271Maker_ValidSignature() public {
        uint256 deadline = block.timestamp + 1 days;

        // use mock ERC-1271 wallet as maker
        address erc1271Maker = address(mockERC1271Wallet);

        uint256 erc1271TokenId = TOKEN_ID + 100;
        IMarketplace.Order memory order = _createOrder(
            erc1271Maker,
            address(0),
            address(erc721),
            erc1271TokenId,
            address(erc20),
            AMOUNT,
            MIN_RECEIVE,
            NONCE,
            deadline
        );

        // mint NFT to maker (EOA) first, then transfer to ERC-1271 wallet
        erc721.safeMint(maker, erc1271TokenId);
        vm.prank(maker);
        erc721.safeTransferFrom(maker, erc1271Maker, erc1271TokenId);

        // approve marketplace for NFT using contract's function
        MockERC1271(erc1271Maker).approveForAll(
            address(erc721),
            address(marketplace),
            true
        );

        // calculate EIP-712 digest
        bytes32 digest = marketplace.getOrderDigest(order);

        // set hash as valid in mock wallet
        mockERC1271Wallet.setValidHash(digest, true);

        // create signature (can be empty or any bytes for ERC-1271)
        bytes memory signature = abi.encodePacked(
            bytes32(0),
            bytes32(0),
            uint8(0)
        );

        _approveERC20(erc20, address(marketplace), taker, AMOUNT);

        uint256 makerBalanceBefore = erc20.balanceOf(erc1271Maker);

        // execute fill
        vm.prank(taker);
        marketplace.fill(
            order,
            signature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );

        // assert
        assertEq(erc721.ownerOf(erc1271TokenId), recipient);
        assertEq(erc20.balanceOf(erc1271Maker), makerBalanceBefore + AMOUNT);
        assertTrue(marketplace.nonceUsedOrCanceled(erc1271Maker, NONCE));
    }

    /// @notice ERC-1271 maker: invalid signature
    function test_Fill_ERC1271Maker_InvalidSignature() public {
        uint256 deadline = block.timestamp + 1 days;

        address erc1271Maker = address(mockERC1271Wallet);

        uint256 erc1271TokenId = TOKEN_ID + 100;
        IMarketplace.Order memory order = _createOrder(
            erc1271Maker,
            address(0),
            address(erc721),
            erc1271TokenId,
            address(erc20),
            AMOUNT,
            MIN_RECEIVE,
            NONCE,
            deadline
        );

        erc721.safeMint(maker, erc1271TokenId);
        vm.prank(maker);
        erc721.safeTransferFrom(maker, erc1271Maker, erc1271TokenId);

        MockERC1271(erc1271Maker).approveForAll(
            address(erc721),
            address(marketplace),
            true
        );

        bytes32 digest = marketplace.getOrderDigest(order);

        // set hash as INVALID in mock wallet
        mockERC1271Wallet.setValidHash(digest, false);

        // create signature
        bytes memory signature = abi.encodePacked(
            bytes32(0),
            bytes32(0),
            uint8(0)
        );

        _approveERC20(erc20, address(marketplace), taker, AMOUNT);

        // should revert with InvalidSignature
        vm.prank(taker);
        vm.expectRevert(
            abi.encodeWithSelector(
                Marketplace.InvalidSignature.selector,
                erc1271Maker
            )
        );
        marketplace.fill(
            order,
            signature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );
    }
}
