// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.17;

import { Distributor } from "../../contracts/Distributor.sol";
import { IAccessControlManager } from "../../contracts/interfaces/IAccessControlManager.sol";
import { GatedMockToken } from "../../contracts/mock/GatedMockToken.sol";
import { Errors } from "../../contracts/utils/Errors.sol";
import { Fixture } from "../Fixture.t.sol";

contract GatedMockTokenTest is Fixture {
    GatedMockToken public token;

    event MinterAdded(address indexed minter);
    event MinterRemoved(address indexed minter);

    function setUp() public override {
        super.setUp();
        Distributor distributor = Distributor(deployUUPS(address(new Distributor()), hex""));
        distributor.initialize(IAccessControlManager(address(accessControlManager)));
        token = new GatedMockToken("aglaMerkl", "aglaMerkl", 6, address(distributor));
    }

    function test_Constructor() public view {
        assertEq(token.name(), "aglaMerkl");
        assertEq(token.symbol(), "aglaMerkl");
        assertEq(token.decimals(), 6);
        assertEq(token.totalSupply(), 0);
        assertEq(address(token.accessControlManager()), address(accessControlManager));
    }

    function test_RevertWhen_DistributorNotInitialized() public {
        address distributor = deployUUPS(address(new Distributor()), hex"");
        vm.expectRevert(Errors.ZeroAddress.selector);
        new GatedMockToken("aglaMerkl", "aglaMerkl", 6, distributor);
    }

    function test_Mint_GuardianAndGovernor() public {
        vm.prank(guardian);
        token.mint(alice, 1);
        vm.prank(governor);
        token.mint(alice, 2);
        assertEq(token.balanceOf(alice), 3);
    }

    function test_RevertWhen_MintNotTrusted() public {
        // The deployer of the token has no specific right
        vm.expectRevert(Errors.NotTrusted.selector);
        token.mint(alice, 1);

        vm.prank(alice);
        vm.expectRevert(Errors.NotTrusted.selector);
        token.mint(alice, 1);
    }

    function test_Mint_FormerGuardian() public {
        accessControlManager.toggleGuardian(guardian);
        vm.prank(guardian);
        vm.expectRevert(Errors.NotTrusted.selector);
        token.mint(alice, 1);
    }

    function test_AddAndRemoveMinter() public {
        vm.expectEmit(true, false, false, true, address(token));
        emit MinterAdded(alice);
        vm.prank(guardian);
        token.addMinter(alice);
        assertTrue(token.minters(alice));

        vm.prank(alice);
        token.mint(bob, 1);
        assertEq(token.balanceOf(bob), 1);

        vm.expectEmit(true, false, false, true, address(token));
        emit MinterRemoved(alice);
        vm.prank(guardian);
        token.removeMinter(alice);
        assertFalse(token.minters(alice));

        vm.prank(alice);
        vm.expectRevert(Errors.NotTrusted.selector);
        token.mint(bob, 1);
    }

    function test_RevertWhen_MinterManagesMinters() public {
        vm.prank(guardian);
        token.addMinter(alice);

        vm.startPrank(alice);
        vm.expectRevert(Errors.NotGovernorOrGuardian.selector);
        token.addMinter(bob);
        vm.expectRevert(Errors.NotGovernorOrGuardian.selector);
        token.removeMinter(alice);
        vm.stopPrank();
    }

    function test_RevertWhen_AddMinterZeroAddress() public {
        vm.prank(guardian);
        vm.expectRevert(Errors.ZeroAddress.selector);
        token.addMinter(address(0));
    }

    function test_Burn() public {
        vm.prank(guardian);
        token.mint(alice, 3);
        vm.prank(alice);
        token.burn(1);
        assertEq(token.balanceOf(alice), 2);
        assertEq(token.totalSupply(), 2);
    }
}
