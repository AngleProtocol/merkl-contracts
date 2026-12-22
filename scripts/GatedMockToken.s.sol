// SPDX-License-Identifier: BUSL-1.1
pragma solidity ^0.8.17;

import { console } from "forge-std/console.sol";

import { BaseScript } from "./utils/Base.s.sol";
import { GatedMockToken } from "../contracts/mock/GatedMockToken.sol";

// NOTE: to mint, `scripts/MockToken.s.sol:Mint` also works with this token as long as the sender is a guardian or a minter

// Deploy script
contract Deploy is BaseScript {
    // forge script scripts/GatedMockToken.s.sol:Deploy --rpc-url <network> --sender <guardian> --broadcast --verify
    function run() external broadcast {
        // MODIFY THESE VALUES TO SET YOUR DESIRED TOKEN PARAMETERS
        string memory name = "aglaMerkl";
        string memory symbol = "aglaMerkl";
        uint8 decimals = 18;
        // Check that this is the right address on the chain you are deploying to
        address distributor = 0x3Ef3D8bA38EBe18DB133cEc108f4D14CE00Dd9Ae;
        _run(name, symbol, decimals, distributor);
    }

    function run(string memory name, string memory symbol, uint8 decimals, address distributor) external broadcast {
        _run(name, symbol, decimals, distributor);
    }

    function _run(string memory name, string memory symbol, uint8 decimals, address distributor) internal {
        console.log("DEPLOYER_ADDRESS:", broadcaster);

        GatedMockToken token = new GatedMockToken(name, symbol, decimals, distributor);
        console.log("GatedMockToken deployed at:", address(token));
        console.log("AccessControlManager:", address(token.accessControlManager()));

        // Anyone can deploy the token, but only a guardian can mint the initial supply
        if (token.accessControlManager().isGovernorOrGuardian(broadcaster)) {
            token.mint(broadcaster, 1_000_000_000 * 10 ** decimals);
            console.log("Initial supply minted to deployer");
        } else {
            console.log("Deployer is not a guardian: no initial supply minted");
        }
    }
}

// AddMinter script (sender must be a guardian)
contract AddMinter is BaseScript {
    function run(address token, address minter) external broadcast {
        GatedMockToken(token).addMinter(minter);
        console.log("Added minter:", minter);
    }
}

// RemoveMinter script (sender must be a guardian)
contract RemoveMinter is BaseScript {
    function run(address token, address minter) external broadcast {
        GatedMockToken(token).removeMinter(minter);
        console.log("Removed minter:", minter);
    }
}
