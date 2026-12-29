# Simple Mantle Node

## Required Software

- [docker](https://docs.docker.com/engine/install/)
- [node](https://nodejs.org/en/download/)
- [foundry](https://github.com/foundry-rs/foundry/releases)
- [zstd](https://github.com/facebook/zstd)
- [aira2](https://aria2.github.io/)
## Recommended Hardware

- 16GB+ RAM
- 8C+ CPU
- 5T+ disk(HDD works for now, SSD is better)
- 10mb/s+ download

## Installation and Setup Instructions

### Init to generate the 'jwt_secret_txt' file and the 'p2p_node_key_txt'

```sh
cd networks/


mkdir -p mainnet/secret

node -e "console.log(require('crypto').randomBytes(32).toString('hex'))" > mainnet/secret/jwt_secret_txt

# any random 32-byte hex works as the op-node p2p key
openssl rand -hex 32 > mainnet/secret/p2p_node_key_txt
```

### Operating the Node

#### Download latest snapshot from mantle

After mantle upgrade to v2, you have to start the node with latest snapshot.

You can choose different types of node running modes (fullnode or archive) based on your needs, thus selecting different snapshots for node synchronization. Additionally, we provide download links for snapshots in different regions to expedite your snapshot downloads. (Given that fullnode snapshots are relatively small, we will not provide additional download links.) Currently supported regions include:

You need to get the latest tarball date first:
```sh
MAINNET_CURRENT_TARBALL_DATE=`curl https://s3.ap-southeast-1.amazonaws.com/snapshot.mantle.xyz/current.info`
```

Then replace the MAINNET_CURRENT_TARBALL_DATE in the link below:
- **Archive**
  - **Asia:** https://s3.ap-southeast-1.amazonaws.com/snapshot.mantle.xyz/${MAINNET_CURRENT_TARBALL_DATE}-mainnet-chaindata.tar.zst
- **Fullnode**
  - **Asia:** https://s3.ap-southeast-1.amazonaws.com/snapshot.mantle.xyz/${MAINNET_CURRENT_TARBALL_DATE}-mainnet-full-chaindata.tar.zst

example:

```sh
mkdir -p ./data/mainnet-geth

# Download latest snapshot tarball
# You can choose one of two ways to download，Using aria2c to download can improve download speed, but you need to install aria2
MAINNET_CURRENT_TARBALL_DATE=`curl https://s3.ap-southeast-1.amazonaws.com/snapshot.mantle.xyz/current.info`
1.
wget -c https://s3.ap-southeast-1.amazonaws.com/snapshot.mantle.xyz/${MAINNET_CURRENT_TARBALL_DATE}-mainnet-chaindata.tar.zst
2.
aria2c -x 16 -s 16 -k 100M https://s3.ap-southeast-1.amazonaws.com/snapshot.mantle.xyz/${MAINNET_CURRENT_TARBALL_DATE}-mainnet-chaindata.tar.zst

#Then you can verify your download
MAINNET_CURRENT_TARBALL_CHECKSUM=`curl https://s3.ap-southeast-1.amazonaws.com/snapshot.mantle.xyz/${MAINNET_CURRENT_TARBALL_DATE}-mainnet-chaindata.tar.zst.sha256sum | awk '{print $1}'`
echo "${MAINNET_CURRENT_TARBALL_CHECKSUM} *${MAINNET_CURRENT_TARBALL_DATE}-mainnet-chaindata.tar.zst" | shasum -a 256 --check

# You should get the following output:
# ${MAINNET_CURRENT_TARBALL_DATE}-mainnet-chaindata.tar.zst: OK

# unzip snapshot to the ledger path:
tar --use-compress-program=unzstd -xvf ${MAINNET_CURRENT_TARBALL_DATE}-mainnet-chaindata.tar.zst -C ./data/mainnet-geth

```

Check the data was unarchived successfully:

```sh
$ ls ./data/mainnet-geth
chaindata
```

#### Start

```sh
export L1_RPC_MAINNET='https://rpc.ankr.com/eth'  #please replace
docker-compose -f docker-compose-mainnetv2-upgrade-da-indexer.yml up -d
```

Will start the node in a detatched shell (`-d`), meaning the node will continue to run in the background.
You will need to run this again if you ever turn your machine off.

The first time you start the node it synchronizes from regenesis (December 1th, 2022) to the present.
This process takes hours.

NOTE: this default without history data of v1 if you want to query mantle v1 data:

besides v2 snapshot(you still need untar v2 snapshot to ./data/mainnet-geth) , you also need download v1 snapshot and start with docker-compose-mainnetv1.yml,this will give you a full data mantle rpc but need more disk :
``` 
cd networks
wget https://s3.ap-southeast-1.amazonaws.com/snapshot.mantle.xyz/historyrpcdata-mainnet-chaindata.tar.zst

tar --use-compress-program=unzstd -xvf historyrpcdata-mainnet-chaindata.tar.zst -C ./data/gethv1
docker-compose -f docker-compose-mainnetv1.yml up -d
``` 

#### Start with L1 beacon chain（recommend）

use L1 beacon chain to pull the data for rollup node, 

you need to edit L1_BEACON_MAINNET and L1_RPC_MAINNET

L1_BEACON_MAINNET is for querying data from eth blob

then start with

```
export L1_RPC_MAINNET='https://rpc.ankr.com/eth'  #please replace
export L1_BEACON_MAINNET='https://eth-beacon-chain.drpc.org/rest/'  #please replace
docker-compose -f docker-compose-mainnetv2-upgrade-beacon.yml up -d 
```

#### Start a reth-based node (alternative execution client)

If you'd rather run [reth](https://github.com/paradigmxyz/reth) instead of op-geth as the execution client, use `docker-compose-mainnet-reth.yml`. It uses the L1 beacon chain to pull data for the rollup node (same as above), so you need `L1_RPC_MAINNET` and `L1_BEACON_MAINNET` set the same way.

Recommended hardware for the reth node: 16GB+ RAM, 8C+ CPU, 500GB+ SSD. The compressed snapshot is ~55GB.

reth only starts from the official reth snapshot (published weekly) — there's no genesis-sync path. The reth service refuses to start until a restore has **completed**: `mainnet/restore-reth-snapshot.sh` writes `./data/mainnet-reth/.snapshot-restored` only after the download, SHA-256 check and extraction all succeed, and `op-reth` checks for that marker at startup. Restore the snapshot before the first `up -d`:

```sh
# needs curl, tar, zstd and shasum/sha256sum; uses aria2c for a faster parallel download if installed
./mainnet/restore-reth-snapshot.sh
# or pin a specific snapshot: SNAPSHOT_DATE=20261129 ./mainnet/restore-reth-snapshot.sh
```

The script stops on the first failure (download, checksum mismatch, or extraction) and never leaves a partially restored `./data/mainnet-reth` in place: it extracts into a temporary directory under `./data/` and only moves it into place after extraction succeeds. If it fails, fix the cause, remove any leftover `./data/.mainnet-reth.restore.*` directory, and run it again.

If you restore by hand instead, run the steps with `set -e` and **do not extract if the checksum check fails**:

```sh
set -euo pipefail
BASE=https://s3.ap-southeast-1.amazonaws.com/snapshot.mantle.xyz
DATE=$(curl -fsSL $BASE/current-reth.info)
curl -fL -C - -o ${DATE}-mainnet-reth.tar.zst $BASE/${DATE}-mainnet-reth.tar.zst
curl -fsSL $BASE/${DATE}-mainnet-reth.tar.zst.sha256sum | shasum -a 256 --check   # must print OK
mkdir -p ./data/mainnet-reth.tmp
tar --use-compress-program=unzstd -xf ${DATE}-mainnet-reth.tar.zst -C ./data/mainnet-reth.tmp
mv ./data/mainnet-reth.tmp ./data/mainnet-reth
echo "$DATE restored" > ./data/mainnet-reth/.snapshot-restored
```

The snapshot unpacks to ~110GB; once the restore has finished you can delete the `.tar.zst` file to free ~55GB.

Then bring the stack up:

```sh
export L1_RPC_MAINNET='https://rpc.ankr.com/eth'  #please replace
export L1_BEACON_MAINNET='https://eth-beacon-chain.drpc.org/rest/'  #please replace

docker-compose -f docker-compose-mainnet-reth.yml up -d
```

`L1_RPC_MAINNET` / `L1_BEACON_MAINNET` must be `export`-ed in the **same shell session** right before `up -d`: if they're missing, docker-compose silently substitutes an empty string and op-node can't sync from L1.

The snapshot is taken weekly (Sunday), so a fresh node starts up to a week behind and catches up at roughly 10-15 blocks/s (about 2.5 hours for 3 days of blocks on an 8-core / SSD machine). Until it has caught up, recent blocks return `null` locally.

**Query through the `proxyd` service, not `op-reth` directly** (`${PROXYD_HTTP_PORT:-1545}` / `${PROXYD_WS_PORT:-1546}` on the host, default `http://localhost:1545`). reth only has chain data from block `87370342` onward (where the official reth snapshot starts), and `eth_getProof` is heavier on reth. `proxyd` forwards both to the public RPC (`rpc.mantle.xyz`) instead of failing locally — see `mainnet/proxyd.toml` for the exact routing rules. Querying `op-reth`'s own port directly (`${VERIFIER_HTTP_PORT:-8545}`) skips this fallback: pre-cutoff blocks come back as `null` / empty.

The fallback has limits worth knowing:

- **HTTP only.** Height-based fallback for historical blocks and the `eth_getProof` forwarding apply to HTTP requests (`:1545`). WebSocket (`:1546`) always stays on local reth, so pre-cutoff queries over WS return `null` / empty.
- **Don't mix both sides of the cutoff in one HTTP batch.** If a JSON-RPC batch contains requests for blocks above and below `87370342`, the local result for the recent block can succeed while the older request in the same batch returns `null` without falling back. Split such batches.
- **Filters are local.** `eth_newFilter` / `eth_getFilterChanges` and the other filter methods always run on local reth (a filter must live on the backend that created it), so they only see blocks from `87370342` onward. Use `eth_getLogs` for historical log queries — it falls back to the public RPC for pre-cutoff ranges.

By default every published port (proxyd `:1545`/`:1546`, reth `:8545`/`:8546`, op-node `:9545`) binds to `127.0.0.1` only, and the Engine API (`8551`) is not published at all. To serve other hosts, set `BIND_ADDR` (e.g. `BIND_ADDR=0.0.0.0`) before `up -d` and put your own firewall / auth in front — ideally expose only proxyd.

`debug_trace*` is served by your local reth (native tracers such as `callTracer` / `prestateTracer`, and simple JS tracers). The public RPC does not expose the `debug_*` namespace, so tracing blocks below `87370342` is not available.

Check that it's syncing:

```sh
# local height (through proxyd) vs. the public RPC
cast bn --rpc-url http://localhost:1545
cast bn --rpc-url https://rpc.mantle.xyz

# rollup node sync status; safe_l2 / finalized_l2 may take ~30 minutes to start moving
cast rpc optimism_syncStatus --rpc-url localhost:9545 | jq .safe_l2.number

# confirm the running image tags (op-reth mantle-v1.6.3, op-node v1.6.2)
docker-compose -f docker-compose-mainnet-reth.yml images
```

To stop / restart / view logs, use the same commands as below with `-f docker-compose-mainnet-reth.yml`; the services are `op-reth`, `proxyd` and `op-node`. To restore from a newer snapshot, `down`, `rm -rf ./data/mainnet-reth`, and repeat the download / unzip steps above.

#### Stop

```sh
docker-compose -f docker-compose-mainnetv2-upgrade-da-indexer.yml down

```

Will shut down the node without wiping any volumes.
You can safely run this command and then restart the node again.

#### Wipe

```sh
docker-compose -f docker-compose-mainnetv2-upgrade-da-indexer.yml down -v
```

Will completely wipe the node by removing the volumes that were created for each container.
Note that this is a destructive action, be very careful!

#### Logs

```sh
docker-compose logs <service name>
```

Will display the logs for a given service.
You can also follow along with the logs for a service in real time by adding the flag `-f`.

The available services are:

- [`op-geth`](#mantle-node)
- [`op-node`](#mantle-node)


# Upgrade for historical user
> **Note:** When upgrading, please follow the correct update order: update **mantle-op-geth** first, then update **mantle-op-node**. Reversing this order may cause unexpected issues.
> 
> ⚠️ **Important for v1.5.4 Upgrade:** When updating to v1.5.4 version, you must ensure that mantle-op-geth starts before mantle-op-node. Failure to follow this order may cause chain fork. If a fork occurs, please rebuild the RPC node by following the full setup instructions in this document.
>
> ⚠️ **Important for v1.7.0 Upgrade (Elysium, adapts to L1 Glamsterdam):**
> - **Upgrade before the mainnet L1 Glamsterdam activation at 2027-01-26 14:40:23 UTC.** Both `mantle-op-geth` and `mantle-op-node` must run `v1.7.0` (`mantlenetworkio/mantle-op-geth:v1.7.0`, `mantlenetworkio/mantle-op-node:v1.7.0`, amd64 + arm64). Nodes still on an older version will stop following the chain after the activation.
> - **If you run your own L1 (Ethereum) node**, upgrade it to **geth v1.17.12 + lighthouse v9.0.0** (EIP-8560) **before 2027-01-07 06:27 UTC**, and in any case before 2027-01-26. Third-party L1 RPC / beacon providers handle this themselves.
> - Upgrading directly from `v1.5.4` (or any `v1.6.x`) to `v1.7.0` is supported; no intermediate version is needed. No resync or snapshot is required.
> - Keep the order: `mantle-op-geth` must be up (healthy) before `mantle-op-node` starts.
> - `L1_RPC_MAINNET` / `L1_BEACON_MAINNET` must be `export`-ed in the **same shell session** right before `up -d`. If they are missing, docker-compose silently substitutes an empty string and op-node cannot sync from L1.
> - **docker-compose v1 (1.29.x) users:** recreating an existing container in place (`up -d` without `down` first) fails with `KeyError: 'ContainerConfig'` on these images, leaving `mantle-op-geth` stopped. Always run `down` before `up -d` as shown below, or use Docker Compose v2 (`docker compose ...`).
> - Give op-geth time to shut down cleanly (archive nodes in particular): use `down -t 300` instead of the default 10-second timeout.

## 1 Stop historical node

```
# give op-geth up to 300s to shut down cleanly; use the compose file your node was started with
docker-compose -f docker-compose-mainnetv2-upgrade-da-indexer.yml down -t 300
```

## 2 Pull the latest code of this repo

```
# If your local code have changes, please use 'git stash' to cache first

git pull 
```

**If you start the node using your own way, please refer to the three files from this upgrade. Otherwise, it may cause irreversible damage to the node.**

## 3 Operating the Node

### 3.1 start with mantle da-indexer


```
export L1_RPC_MAINNET='https://rpc.ankr.com/eth'  #please replace
docker-compose -f docker-compose-mainnetv2-upgrade-da-indexer.yml up -d
```
NOTE: this default without history data of v1 if you want to query mantle v1 data:

besides v2 snapshot(you still need untar v2 snapshot to ./data/mainnet-geth) , you also need download v1 snapshot and start with docker-compose-mainnetv1.yml,this will give you a full data mantle rpc but need more disk :
``` 
cd networks
wget https://s3.ap-southeast-1.amazonaws.com/snapshot.mantle.xyz/historyrpcdata-mainnet-chaindata.tar.zst

tar --use-compress-program=unzstd -xvf historyrpcdata-mainnet-chaindata.tar.zst -C ./data/gethv1
docker-compose -f docker-compose-mainnetv1.yml up -d
``` 

### 3.2 start with L1 beacon chain（recommend）

use L1 beacon chain to pull the data for rollup node

you need to edit L1_BEACON_MAINNET and L1_RPC_MAINNET

L1_BEACON_MAINNET is for querying data from eth blob


then start with

```
export L1_RPC_MAINNET='https://rpc.ankr.com/eth'  #please replace
export L1_BEACON_MAINNET='https://eth-beacon-chain.drpc.org/rest/'  #please replace
docker-compose -f docker-compose-mainnetv2-upgrade-beacon.yml up -d 
```

### 3.3 Verify the upgrade landed

Confirm the new version is actually running instead of assuming `up -d` succeeded:

```
docker exec <op-geth container name> geth version        # Version: v1.7.0 / Git Commit: a45c5d3f
docker exec <op-node container name> op-node --version   # op-node version v1.7.0-95c43e68-...
```

Then check that the node keeps following the chain (op-geth usually becomes healthy within a few minutes; `safe_l2` / `finalized_l2` keep advancing):

```
# local head vs. the public RPC
curl -s -X POST -H 'Content-Type: application/json' --data '{"jsonrpc":"2.0","method":"eth_blockNumber","params":[],"id":1}' http://127.0.0.1:8545
curl -s -X POST -H 'Content-Type: application/json' --data '{"jsonrpc":"2.0","method":"eth_blockNumber","params":[],"id":1}' https://rpc.mantle.xyz
# rollup node sync status
curl -s -X POST -H 'Content-Type: application/json' --data '{"jsonrpc":"2.0","method":"optimism_syncStatus","params":[],"id":1}' http://127.0.0.1:9545
```

## How To Check If The Deployment Is Successful

### Check Service

If the service status is 'up,' it means that the service has started without any issues.

```sh
docker-compose -f docker-compose-mainnetv2-upgrade-da-indexer.yml ps
```

### Check Data

Use the command 'cast bn' to execute multiple times and check if the height increases.

example:

```sh
cast bn
cast bn --rpc-url  https://rpc.mantle.xyz
```

Use the command 'cast rpc optimism_syncStatus' to execute multiple times and check if the safe_l2 and inalized_l2 increases.
It may need to be increased after thirty minutes

example:

```sh
cast rpc optimism_syncStatus --rpc-url localhost:9545 |jq .finalized_l2.number

cast rpc optimism_syncStatus --rpc-url localhost:9545 |jq .safe_l2.number
```
