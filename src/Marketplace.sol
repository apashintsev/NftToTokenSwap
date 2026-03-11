// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {EIP712} from "@openzeppelin/utils/cryptography/EIP712.sol";
import {SignatureChecker} from "@openzeppelin/utils/cryptography/SignatureChecker.sol";
import {IERC721} from "@openzeppelin/interfaces/IERC721.sol";
import {IERC20} from "@openzeppelin/interfaces/IERC20.sol";
import {SafeERC20} from "@openzeppelin/token/ERC20/utils/SafeERC20.sol";
import {IERC20Permit} from "@openzeppelin/token/ERC20/extensions/IERC20Permit.sol";
import {IMarketplace} from "./IMarketplace.sol";

contract Marketplace is EIP712, IMarketplace {
    using SafeERC20 for IERC20;

    bytes32 private constant ORDER_TYPEHASH =
        keccak256(
            "Order(address maker,address taker,address nft,uint256 tokenId,address paymentToken,uint256 amount,uint256 minReceive,uint256 nonce,uint256 deadline)"
        );

    mapping(address => mapping(uint256 => bool)) public nonceUsedOrCanceled; // k- maker address, v - (nonce, used/canceled)

    event OrderCanceled(address maker, uint256 nonce);
    event OrderFilled(
        bytes32 orderHash,
        address maker,
        address taker,
        address nft,
        uint256 tokenId,
        address paymentToken,
        uint256 netReceived,
        address recipient
    );

    error InvalidAddress();
    error OrderExpired(uint256 deadline, uint256 currentTime);
    error NonceAlreadyUsedOrCanceled(address maker, uint256 nonce);
    error InvalidTaker(address expected, address actual);
    error InvalidSignature(address maker);
    error PermitExpired(uint256 deadline, uint256 currentTime);
    error MinReceiveNotMet(uint256 minReceive, uint256 netReceived);

    constructor() EIP712("Marketplace", "1") {}

    /**
     * @dev Atomically executes two transfers: IERC721 and ERC20 transfers in opposite directions.
     * @param order Order structure
     * @param makerSignature Maker signature
     * @param permitData Permit data for ERC20 token
     * @param recipient NFT receiver address
     */
    function fill(
        Order calldata order,
        bytes calldata makerSignature,
        Permit calldata permitData,
        address recipient
    ) external override {
        if (
            order.maker == address(0) ||
            order.nft == address(0) ||
            order.paymentToken == address(0)
        ) {
            revert InvalidAddress();
        }
        if (block.timestamp > order.deadline) {
            revert OrderExpired(order.deadline, block.timestamp);
        }

        if (nonceUsedOrCanceled[order.maker][order.nonce]) {
            revert NonceAlreadyUsedOrCanceled(order.maker, order.nonce);
        }

        if (order.taker != address(0) && msg.sender != order.taker) {
            revert InvalidTaker(order.taker, msg.sender);
        }

        // or we can use reentrancy guard instead of early mark nonce
        nonceUsedOrCanceled[order.maker][order.nonce] = true;

        // check signature for EOA or smart contract
        bytes32 orderHash = _hashTypedDataV4(hashOrder(order));
        if (
            !SignatureChecker.isValidSignatureNowCalldata(
                order.maker,
                orderHash,
                makerSignature
            )
        ) {
            revert InvalidSignature(order.maker);
        }

        if (permitData.deadline != 0 && permitData.value != 0) {
            if (block.timestamp > permitData.deadline) {
                revert PermitExpired(permitData.deadline, block.timestamp);
            }
            IERC20Permit(order.paymentToken).permit(
                msg.sender,
                address(this),
                permitData.value,
                permitData.deadline,
                permitData.v,
                permitData.r,
                permitData.s
            );
        }

        // transfer erc20 and compute netReceived
        IERC20 token = IERC20(order.paymentToken);
        uint256 makerBalanceBefore = token.balanceOf(order.maker);
        token.safeTransferFrom(msg.sender, order.maker, order.amount);
        uint256 netReceived = token.balanceOf(order.maker) - makerBalanceBefore;

        if (netReceived < order.minReceive) {
            revert MinReceiveNotMet(order.minReceive, netReceived);
        }

        // transfer nft
        address nftRecipient = recipient == address(0) ? msg.sender : recipient;
        IERC721(order.nft).safeTransferFrom(
            order.maker,
            nftRecipient,
            order.tokenId
        );

        emit OrderFilled(
            orderHash,
            order.maker,
            order.taker,
            order.nft,
            order.tokenId,
            order.paymentToken,
            netReceived,
            nftRecipient
        );
    }

    /**
     * @dev Makes the nonce unusable
     * @param nonce for cancellation
     */
    function cancel(uint256 nonce) external override {
        if (nonceUsedOrCanceled[msg.sender][nonce]) {
            revert NonceAlreadyUsedOrCanceled(msg.sender, nonce);
        }
        nonceUsedOrCanceled[msg.sender][nonce] = true;
        emit OrderCanceled(msg.sender, nonce);
    }

    /**
     * @dev Calculates structHash for the order according to EIP-712
     * @param order Order structure
     * @return structHash Hash of the order structure
     */
    function hashOrder(Order calldata order) public pure returns (bytes32) {
        return
            keccak256(
                abi.encode(
                    ORDER_TYPEHASH,
                    order.maker,
                    order.taker,
                    order.nft,
                    order.tokenId,
                    order.paymentToken,
                    order.amount,
                    order.minReceive,
                    order.nonce,
                    order.deadline
                )
            );
    }

    /**
     * @dev Calculates EIP-712 digest for the order (for testing purposes)
     * @param order Order structure
     * @return digest EIP-712 digest ready for signing
     */
    function getOrderDigest(
        Order calldata order
    ) public view returns (bytes32) {
        return _hashTypedDataV4(hashOrder(order));
    }
}
