// SPDX-License-Identifier: MIT
// Compatible with OpenZeppelin Contracts ^5.5.0
pragma solidity ^0.8.33;

import {ERC20} from "@openzeppelin/token/ERC20/ERC20.sol";
import {ERC20Permit} from "@openzeppelin/token/ERC20/extensions/ERC20Permit.sol";

contract StandardERC20WithPermit is ERC20, ERC20Permit {
    constructor()
        ERC20("StandardERC20WithPermit", "SEP")
        ERC20Permit("StandardERC20WithPermit")
    {}

    function mint(address to, uint256 amount) public {
        _mint(to, amount);
    }
}
