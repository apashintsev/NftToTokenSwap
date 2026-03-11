// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.33;

import "forge-std/Test.sol";
import "../src/Marketplace.sol";
import "../src/IMarketplace.sol";
import "./mocks/StandardERC20.sol";
import "./mocks/StandardERC20WithPermit.sol";
import "./mocks/StandardERC721.sol";
import "./MarketplaceBaseTest.sol";
import "./mocks/StandardERC20WithPermit.sol";
import {IERC20} from "@openzeppelin/interfaces/IERC20.sol";
import {IERC20Permit} from "@openzeppelin/token/ERC20/extensions/IERC20Permit.sol";

contract MarketplacePermitEdgeCasesTest is MarketplaceBaseTest {
    StandardERC20WithPermit public erc20Permit;

    function setUp() public override {
        super.setUp();
        erc20Permit = new StandardERC20WithPermit();
        erc20Permit.mint(taker, AMOUNT * 2);
    }


    /// @notice empty permitData (value=0 or deadline=0) -> permit not called, fill works with regular allowance
    function test_Fill_EmptyPermitData_WithAllowance() public {
        uint256 deadline = block.timestamp + 1 days;
        IMarketplace.Order memory order = _createOrder(
            maker,
            address(0),
            address(erc721),
            TOKEN_ID,
            address(erc20Permit),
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

        // taker approves marketplace (regular allowance)
        _approveERC20(erc20Permit, address(marketplace), taker, AMOUNT);

        uint256 makerBalanceBefore = erc20Permit.balanceOf(maker);

        // fill with empty permitData
        vm.prank(taker);
        vm.expectEmit(true, true, true, true);
        emit Marketplace.OrderFilled(
            digest,
            maker,
            address(0),
            address(erc721),
            TOKEN_ID,
            address(erc20Permit),
            AMOUNT,
            recipient
        );
        marketplace.fill(
            order,
            makerSignature,
            IMarketplace.Permit(0, 0, 0, 0, 0), // empty permitData
            recipient
        );

        // assert
        assertEq(erc721.ownerOf(TOKEN_ID), recipient);
        assertEq(erc20Permit.balanceOf(maker), makerBalanceBefore + AMOUNT);
        assertTrue(marketplace.nonceUsedOrCanceled(maker, NONCE));
    }

    /// @notice expired permit should revert with PermitExpired
    function test_Fill_ExpiredPermit() public {
        uint256 deadline = block.timestamp + 1 days;
        uint256 permitDeadline = block.timestamp + 1 hours;
        IMarketplace.Order memory order = _createOrder(
            maker,
            address(0),
            address(erc721),
            TOKEN_ID,
            address(erc20Permit),
            AMOUNT,
            MIN_RECEIVE,
            NONCE,
            deadline
        );

        (, bytes memory makerSignature) = _signOrder(marketplace, order, makerPrivateKey);

        // permit signature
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

        // time to after permit deadline
        vm.warp(permitDeadline + 1);

        IMarketplace.Permit memory permitData = IMarketplace.Permit({
            value: AMOUNT,
            deadline: permitDeadline,
            v: permitV,
            r: permitR,
            s: permitS
        });

        // should revert with PermitExpired
        vm.prank(taker);
        vm.expectRevert(
            abi.encodeWithSelector(
                Marketplace.PermitExpired.selector,
                permitDeadline,
                block.timestamp
            )
        );
        marketplace.fill(
            order,
            makerSignature,
            permitData,
            recipient
        );
    }

    /// @notice invalid permit signature should revert from permit() call
    function test_Fill_InvalidPermitSignature() public {
        uint256 deadline = block.timestamp + 1 days;
        uint256 permitDeadline = block.timestamp + 1 days;
        IMarketplace.Order memory order = _createOrder(
            maker,
            address(0),
            address(erc721),
            TOKEN_ID,
            address(erc20Permit),
            AMOUNT,
            MIN_RECEIVE,
            NONCE,
            deadline
        );

        (, bytes memory makerSignature) = _signOrder(marketplace, order, makerPrivateKey);

        bytes32 randomHash = keccak256("random");
        (uint8 permitV, bytes32 permitR, bytes32 permitS) = vm.sign(
            9999999, // random pk
            randomHash
        );

        IMarketplace.Permit memory permitData = IMarketplace.Permit({
            value: AMOUNT,
            deadline: permitDeadline,
            v: permitV,
            r: permitR,
            s: permitS
        });

        // should revert from permit() call
        vm.prank(taker);
        vm.expectRevert();
        marketplace.fill(
            order,
            makerSignature,
            permitData,
            recipient
        );
    }

    /// @notice permit value less than amount - permit passes but transferFrom reverts
    function test_Fill_PermitValueLessThanAmount() public {
        uint256 deadline = block.timestamp + 1 days;
        uint256 permitDeadline = block.timestamp + 1 days;
        IMarketplace.Order memory order = _createOrder(
            maker,
            address(0),
            address(erc721),
            TOKEN_ID,
            address(erc20Permit),
            AMOUNT,
            MIN_RECEIVE,
            NONCE,
            deadline
        );

        (, bytes memory makerSignature) = _signOrder(marketplace, order, makerPrivateKey);

        // create permit signature with value = AMOUNT - 1 (less than order amount)
        uint256 permitValue = AMOUNT - 1;
        bytes32 permitDigest = _getPermitDigest(
            address(erc20Permit),
            taker,
            address(marketplace),
            permitValue,
            permitDeadline
        );
        (uint8 permitV, bytes32 permitR, bytes32 permitS) = vm.sign(
            takerPrivateKey,
            permitDigest
        );

        IMarketplace.Permit memory permitData = IMarketplace.Permit({
            value: permitValue,
            deadline: permitDeadline,
            v: permitV,
            r: permitR,
            s: permitS
        });

        // permit should pass, transferFrom should revert because of insufficient allowance
        vm.prank(taker);
        vm.expectRevert();
        marketplace.fill(
            order,
            makerSignature,
            permitData,
            recipient
        );
    }
}

