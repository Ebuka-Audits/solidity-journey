//SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Script} from "forge-std/Script.sol";
import {LendingPool} from "../src/LendingPool.sol";

contract DeployLendingPool is Script {
    function run() external returns (LendingPool) {
        vm.startBroadcast();
        LendingPool pool = new LendingPool(500, 0, address(0));
        vm.stopBroadcast();
        return pool;
    }
}
