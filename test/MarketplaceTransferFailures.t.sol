// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.33;

import "forge-std/Test.sol";
import "../src/Marketplace.sol";
import "../src/IMarketplace.sol";
import "./mocks/StandardERC20.sol";
import "./mocks/StandardERC721.sol";
import "./mocks/NonReceiverContract.sol";
import "./MarketplaceBaseTest.sol";
import {IERC20} from "@openzeppelin/interfaces/IERC20.sol";

contract MarketplaceTransferFailuresTest is MarketplaceBaseTest {
    NonReceiverContract public nonReceiver;
    uint256 public otherPrivateKey = 9999999;
    address public other;

    function setUp() public override {
        super.setUp();
        nonReceiver = new NonReceiverContract();
        other = vm.addr(otherPrivateKey);
    }

    /// @notice maker does not own tokenId - safeTransferFrom should revert
    function test_Fill_MakerDoesNotOwnTokenId() public {
        uint256 deadline = block.timestamp + 1 days;

        // mint NFT to other address, not maker
        erc721.safeMint(other, TOKEN_ID + 1);

        // create order with tokenId that maker doesn't own
        IMarketplace.Order memory order = _createOrder(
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

        (, bytes memory makerSignature) = _signOrder(
            marketplace,
            order,
            makerPrivateKey
        );

        _approveERC20(erc20, address(marketplace), taker, AMOUNT);

        // fill should revert because maker doesn't own the NFT
        vm.prank(taker);
        vm.expectRevert();
        marketplace.fill(
            order,
            makerSignature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );
    }

    /// @notice maker does not approve marketplace - safeTransferFrom should revert
    function test_Fill_MakerDoesNotApproveMarketplace() public {
        uint256 deadline = block.timestamp + 1 days;

        erc721.safeMint(maker, TOKEN_ID + 1);

        // revoke approval
        vm.prank(maker);
        erc721.setApprovalForAll(address(marketplace), false);

        IMarketplace.Order memory order = _createOrder(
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

        (, bytes memory makerSignature) = _signOrder(
            marketplace,
            order,
            makerPrivateKey
        );

        _approveERC20(erc20, address(marketplace), taker, AMOUNT);

        // fill should revert because maker didn't approve marketplace
        vm.prank(taker);
        vm.expectRevert();
        marketplace.fill(
            order,
            makerSignature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );
    }

    /// @notice recipient = contract that doesn't accept ERC721 - safeTransferFrom should revert
    function test_Fill_RecipientDoesNotAcceptERC721() public {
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

        // fill should revert because recipient contract doesn't implement IERC721Receiver
        vm.prank(taker);
        vm.expectRevert();
        marketplace.fill(
            order,
            makerSignature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            address(nonReceiver)
        );
    }

    /// @notice taker does not have sufficient balance - transferFrom should revert
    function test_Fill_TakerInsufficientBalance() public {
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

        _approveERC20(erc20, address(marketplace), taker, AMOUNT * 2); // approve is enough

        // transfer tokens away from taker to leave insufficient balance
        uint256 currentBalance = erc20.balanceOf(taker);
        uint256 amountToTransfer = currentBalance - (AMOUNT - 1); // leave less than AMOUNT
        if (amountToTransfer > 0) {
            vm.prank(taker);
            erc20.transfer(address(0xdead), amountToTransfer);
        }

        // verify taker has insufficient balance
        assertLt(erc20.balanceOf(taker), AMOUNT);

        // fill should revert because taker doesn't have enough balance
        vm.prank(taker);
        vm.expectRevert();
        marketplace.fill(
            order,
            makerSignature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );
    }

    /// @notice taker did not give allowance and permit not provided - transferFrom should revert
    function test_Fill_TakerNoAllowanceNoPermit() public {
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

        // taker does not approve marketplace (no allowance)
        // permitData is empty (no permit)

        assertEq(erc20.allowance(taker, address(marketplace)), 0);

        // fill should revert because taker has no allowance and no permit
        vm.prank(taker);
        vm.expectRevert();
        marketplace.fill(
            order,
            makerSignature,
            IMarketplace.Permit(0, 0, 0, 0, 0),
            recipient
        );
    }
}
