// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {IERC1271} from "@openzeppelin/interfaces/IERC1271.sol";
import {IERC721Receiver} from "@openzeppelin/token/ERC721/IERC721Receiver.sol";
import {IERC721} from "@openzeppelin/interfaces/IERC721.sol";

contract MockERC1271 is IERC1271, IERC721Receiver {
    bytes4 private constant MAGIC_VALUE = 0x1626ba7e;
    mapping(bytes32 => bool) public validHashes;

    function setValidHash(bytes32 hash, bool valid) external {
        validHashes[hash] = valid;
    }

    function isValidSignature(
        bytes32 hash,
        bytes calldata
    ) external view override returns (bytes4 magicValue) {
        return validHashes[hash] ? MAGIC_VALUE : bytes4(0);
    }

    function onERC721Received(
        address,
        address,
        uint256,
        bytes calldata
    ) external pure override returns (bytes4) {
        return IERC721Receiver.onERC721Received.selector;
    }

    function approveForAll(
        address token,
        address operator,
        bool approved
    ) external {
        IERC721(token).setApprovalForAll(operator, approved);
    }
}
