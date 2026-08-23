#!/usr/bin/env bash
set -euo pipefail
: "${REPO_DIR:?}"
cd "${REPO_DIR}/applications/desktop"

echo "== restoring jmp to a pristine copy before patching =="
echo "   --check-files: yarn's default install trusts an internal integrity"
echo "   marker rather than checking disk state, so it can wrongly report"
echo "   'already up-to-date' after we've manually deleted a folder --"
echo "   exactly what just happened. This flag forces a real file check."
rm -rf node_modules/jmp
yarn install --ignore-engines --ignore-scripts --check-files
rm -rf node_modules/jmp/node_modules/zeromq

echo ""
echo "== patching jmp/index.js (dealer/router/sub/pub/rep/req/pair/push/pull + bindSync) =="
python3 <<'PYEOF'
import pathlib

p = pathlib.Path("node_modules/jmp/index.js")
text = p.read_text()

old = '''var crypto = require("crypto");
var uuid = require("uuid/v4");
var zmq = require("zeromq");'''

new = '''var crypto = require("crypto");
var uuid = require("uuid/v4");
var EventEmitter = require("events").EventEmitter;
var zmq6 = require("zeromq");

var ZMQ_CLASS_BY_TYPE = {
    dealer: zmq6.Dealer,
    router: zmq6.Router,
    sub: zmq6.Subscriber,
    pub: zmq6.Publisher,
    rep: zmq6.Reply,
    req: zmq6.Request,
    pair: zmq6.Pair,
    push: zmq6.Push,
    pull: zmq6.Pull,
};

function ZmqCompatSocket(socketType) {
    EventEmitter.call(this);
    var ZmqClass = ZMQ_CLASS_BY_TYPE[socketType];
    if (!ZmqClass) {
        throw new Error("jmp/zmq6-compat: unsupported socket type '" + socketType + "'");
    }
    this._zmq = new ZmqClass();

    var self = this;
    (async function () {
        for await (const frames of self._zmq) {
            self.emit.apply(self, ["message"].concat(frames));
        }
    })().catch(function () {});
    (async function () {
        for await (const event of self._zmq.events) {
            self.emit(event.type, event);
        }
    })().catch(function () {});
}
ZmqCompatSocket.prototype = Object.create(EventEmitter.prototype);
ZmqCompatSocket.prototype.constructor = ZmqCompatSocket;

Object.defineProperty(ZmqCompatSocket.prototype, "identity", {
    get: function () { return this._zmq.routingId; },
    set: function (value) { this._zmq.routingId = value; },
});
ZmqCompatSocket.prototype.connect = function (address) { this._zmq.connect(address); return this; };
ZmqCompatSocket.prototype.bindSync = function (address) {
    this._zmq.bind(address).catch(function () {});
    return this;
};
ZmqCompatSocket.prototype.subscribe = function (topic) { this._zmq.subscribe(topic); return this; };
ZmqCompatSocket.prototype.unsubscribe = function (topic) { this._zmq.unsubscribe(topic); return this; };
ZmqCompatSocket.prototype.monitor = function () { return this; };
ZmqCompatSocket.prototype.unmonitor = function () { return this; };
ZmqCompatSocket.prototype.close = function () { this._zmq.close(); return this; };
ZmqCompatSocket.prototype.send = function (frames, flags) {
    this._zmq.send(frames).catch(function () {});
    return this;
};

var zmq = {
    Socket: ZmqCompatSocket,
    createSocket: function (type) { return new ZmqCompatSocket(type); },
    socket: function (type) { return new ZmqCompatSocket(type); },
};'''

if old not in text:
    print("FAIL: pristine jmp source not found even after fresh install -- something else is wrong, check manually")
else:
    text = text.replace(old, new, 1)
    p.write_text(text)
    print("OK: jmp/index.js patched (fresh copy)")
PYEOF
