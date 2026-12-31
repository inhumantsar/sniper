return function(S, client, eq)
    local event, wait = client.event, client.wait
    local buy, scan = SniperBuyButton, S.scan
    local watch = { id = 4338, name = "Mageweave Cloth", icon = 1, price = 500, limit = 20, enabled = true }
    local attempts, history = SniperDB.attempts, SniperDB.history
    S.ReplaceWatches({ watch })
    SniperDB.logging = true
    S.SetMinimum(5)

    local function supply(quantity, price)
        client.commodities[watch.id] = { { itemID = watch.id, unitPrice = price, quantity = quantity } }
    end
    local function results()
        event("COMMODITY_SEARCH_RESULTS_UPDATED", watch.id)
    end
    local function preview(quantity)
        supply(quantity, 400)
        S.Start(false)
        wait(1.21); results()
        eq(scan.match.quantity, quantity)
        buy:Click()
    end
    local function confirm(quantity)
        preview(quantity)
        event("COMMODITY_PRICE_UPDATED", 400, 400 * quantity)
        eq(scan.pending.attempt.stage, "confirm")
    end
    local function recent()
        local log = SniperDB.debugLog
        return log.entries[(log.next - 2) % 1000 + 1]
    end
    local function lastAttempt() return attempts[#attempts] end
    local function noRecheck()
        eq(scan.pending, nil); eq(scan.recheck, nil); eq(scan.pass, nil)
        eq(buy:IsEnabled(), false)
    end

    -- The failure records the rejected confirmation but does not buy or show a cached offer.
    confirm(9)
    local sends, quotes, confirms, cancels = #client.sent, #client.quotes, #client.confirms, client.cancels
    supply(7, 440); event("COMMODITY_PURCHASE_FAILED")
    local rejected, result = lastAttempt(), recent()
    eq(rejected.status, "failed"); eq(rejected.stage, "confirm")
    eq(rejected.reason, "purchase_failed"); eq(rejected.message, "Purchase failed.")
    eq(rejected.failureCache.order.quantity, 7); eq(rejected.recheck, nil)
    eq(result.reason, "purchase_failed"); eq(result.calls[2].response, "purchase_failed")
    eq(client.cancels, cancels); eq(#history, 0); eq(watch.limit, 20)
    eq(scan.recheck.attemptID, rejected.id); eq(scan.recheck.failed, 9)
    eq(#client.sent, sends); eq(scan.query, nil)
    results(); wait(0.499); eq(#client.sent, sends); eq(scan.match, nil)
    wait(0.001); eq(client.sent[sends + 1], watch.id)
    client.key(); buy:Click(); wait(0.01)
    eq(#client.sent, sends + 1); eq(buy:IsEnabled(), false)
    supply(12, 425); results()
    eq(scan.match.quantity, 5); eq(scan.match.total, 2125)
    eq(rejected.recheck.order.quantity, 5); eq(rejected.recheck.market, 425)
    eq(recent().kind, "recheck"); eq(recent().reason, "retry_reduced"); eq(recent().retryOf, rejected.id)
    local dispatch = recent().dispatch
    eq(dispatch.trigger, "purchase_failed"); eq(dispatch.firstCheckReady, true)
    eq(dispatch.cooldownMs, 500); eq(dispatch.addonWaitMs, 500)
    eq(dispatch.ahUnavailableMs, 0); eq(dispatch.deferredFrames, 1)
    eq(dispatch.throttleReadyEventCount, 0); eq(#dispatch.throttleReadyEvents, 0)
    eq(dispatch.throttleReadyEventSupport.AUCTION_HOUSE_THROTTLED_SYSTEM_READY, false)
    eq(dispatch.throttleReadyEventSupport.AUCTION_HOUSE_THROTTLED_SPECIFIC_SEARCH_READY, false)
    eq(#client.quotes, quotes); eq(#client.confirms, confirms)
    eq(#history, 0); eq(watch.limit, 20)
    buy:Click(); eq(#client.quotes, quotes + 1); eq(client.quotes[quotes + 1][2], 5)
    eq(lastAttempt().retryOf, rejected.id)
    event("COMMODITY_PRICE_UPDATED", 425, 2125)
    event("COMMODITY_PURCHASED", watch.id, 5)
    eq(#history, 1); eq(watch.limit, 15)

    -- The same event at Min Qty cannot create another recheck, even with ample supply.
    confirm(5); event("COMMODITY_PURCHASE_FAILED"); noRecheck()
    eq(lastAttempt().reason, "purchase_failed")
    confirm(9); event("COMMODITY_PURCHASE_FAILED")
    wait(0.5); supply(4, 400); results(); noRecheck()
    eq(lastAttempt().recheck.message, "Supply below Min Qty.")

    -- A quote-stage failure and a generic confirmation error are not explicit confirm rejections.
    preview(9); cancels = client.cancels
    event("COMMODITY_PURCHASE_FAILED"); noRecheck()
    eq(lastAttempt().stage, "quote"); eq(lastAttempt().reason, "purchase_failed")
    eq(client.cancels, cancels + 1)
    confirm(9); event("AUCTION_HOUSE_SHOW_ERROR", 999); noRecheck()
    eq(lastAttempt().reason, "auction_error")

    -- An overlapping quote makes the unkeyed failure ambiguous. Only a matching receipt counts.
    confirm(9)
    C_AuctionHouse.StartCommoditiesPurchase(99, 2)
    event("COMMODITY_PURCHASE_FAILED")
    eq(scan.recheck, nil); eq(lastAttempt().status, "pending")
    wait(12.1); noRecheck()
    eq(lastAttempt().status, "unknown"); eq(lastAttempt().reason, "receipt_timeout")

    -- Stop or close must not revive a recheck when the still-pending receipt fails later.
    confirm(9); S.Stop()
    eq(lastAttempt().status, "pending")
    event("COMMODITY_PURCHASE_FAILED"); noRecheck()
    eq(lastAttempt().reason, "purchase_failed")
    confirm(9); event("AUCTION_HOUSE_CLOSED")
    eq(lastAttempt().status, "pending")
    event("AUCTION_HOUSE_SHOW"); wait(0)
    event("COMMODITY_PURCHASE_FAILED"); noRecheck()
    eq(lastAttempt().reason, "purchase_failed")

    -- An external quote also cancels an already started recheck; late results are ignored.
    confirm(9); event("COMMODITY_PURCHASE_FAILED"); wait(0.5)
    C_AuctionHouse.StartCommoditiesPurchase(99, 2)
    results(); noRecheck()
    eq(recent().reason, "quote_replaced")
    eq(#history, 1); eq(watch.limit, 15)

    -- Replay the error offsets from #874, #884 and #889. Only the search may repeat.
    local function databaseError()
        event("AUCTION_HOUSE_SHOW_ERROR", Enum.AuctionHouseError.DatabaseError)
    end
    local function stalled(delay)
        confirm(9); event("COMMODITY_PURCHASE_FAILED")
        wait(0.5); eq(scan.query.row, watch)
        sends, quotes, confirms = #client.sent, #client.quotes, #client.confirms
        wait(delay); databaseError()
    end
    stalled(0.214)
    wait(0.25); databaseError(); wait(0.24); eq(#client.sent, sends)
    client.throttled = true; wait(0.02); eq(#client.sent, sends)
    client.throttled = false; wait(0.1); eq(#client.sent, sends + 1)
    eq(client.sent[sends + 1], watch.id); eq(buy:IsEnabled(), false)
    wait(0.2); results(); eq(scan.match.quantity, 5)
    eq(#client.quotes, quotes); eq(#client.confirms, confirms)
    local trace = recent()
    eq(trace.reason, "retry_reduced"); eq(trace.retryOf, lastAttempt().id)
    eq(trace.events[1].message, "DatabaseError"); eq(trace.events[1].a, 10)
    eq(trace.events[1].timeMs - trace.calls[1].timeMs, 214)
    eq(trace.calls[1].response, "database_error_retry"); eq(trace.calls[1].durationMs, 824)
    eq(trace.calls[2].api, "SendSearchQuery"); eq(trace.calls[2].durationMs, 200)
    eq(trace.calls[2].response, "COMMODITY_SEARCH_RESULTS_UPDATED")

    stalled(0.239); S.Changed(watch); wait(2); noRecheck()
    eq(#client.sent, sends); eq(recent().reason, "watch_changed")
    stalled(0.230); wait(0.51); eq(#client.sent, sends + 1)
    wait(0.23); databaseError(); wait(0.49); eq(scan.query.waiting, true)
    wait(0.02); noRecheck(); eq(recent().reason, "database_error")
    eq(recent().calls[2].response, "database_error"); eq(#client.sent, sends + 1)
    eq(#client.quotes, quotes); eq(#client.confirms, confirms)

    -- Unkeyed errors can belong to someone else. Accept a late matching result.
    stalled(0.21); wait(0.4); results(); wait(0.2)
    eq(#client.sent, sends); eq(scan.match.quantity, 5)
    eq(recent().calls[1].response, "COMMODITY_SEARCH_RESULTS_UPDATED")
    stalled(0.2); client.throttled = true; wait(1.51); noRecheck()
    eq(#client.sent, sends); eq(recent().reason, "database_error")
    client.throttled = false
    stalled(0.2); wait(0.51); wait(1.51); noRecheck()
    eq(#client.sent, sends + 1); eq(recent().reason, "search_timeout")
    eq(recent().calls[2].durationMs, 1510)

    -- Stop cancels the cooldown. An ordinary search error cannot trigger recovery.
    confirm(9); event("COMMODITY_PURCHASE_FAILED"); sends = #client.sent
    S.Stop(); wait(1); noRecheck(); eq(#client.sent, sends)
    S.Start(false); wait(1.21); databaseError(); wait(0.6)
    eq(#client.sent, sends + 1); results(); eq(scan.match.quantity, 9)
    S.Stop()

    -- Slippage still sends immediately. A later page error restarts at page one,
    -- and a second error releases Auto Scan instead of looping or buying.
    S.Start(true); wait(1.21); results(); buy:Click()
    sends, quotes, confirms = #client.sent, #client.quotes, #client.confirms
    event("COMMODITY_PRICE_UPDATED", 600, 5400); eq(#client.sent, sends + 1)
    client.partial = true; results(); wait(1.21); eq(client.more, watch.id)
    databaseError(); client.partial, client.more = false, nil
    wait(0.51); eq(#client.sent, sends + 2); eq(client.more, nil)
    databaseError(); wait(0.51); eq(scan.recheck, nil); eq(scan.auto, true)
    trace = recent(); eq(trace.reason, "database_error"); eq(trace.dispatch.cooldownMs, 0)
    eq(trace.calls[2].api, "RequestMoreCommoditySearchResults")
    eq(trace.calls[2].response, "database_error_retry"); eq(trace.calls[3].api, "SendSearchQuery")
    wait(1.21); eq(#client.sent, sends + 3); results(); eq(scan.match.quantity, 9)
    eq(#client.quotes, quotes); eq(#client.confirms, confirms); S.Stop()

    -- A busy post cannot interrupt another query's pages or its priority retry.
    local other = { id = 11, name = "Other", icon = 1, price = 500, enabled = true }
    S.ReplaceWatches({ watch, other })
    supply(9, 400)
    S.Start(true); wait(1.21); results(); wait(1.21)
    eq(scan.query.row, other)
    client.bag = { { itemID = other.id, kind = 2, guid = "other", hyperlink = "Other" } }
    local plant = client.find("Button", "Post 1x @ 5s: Other")
    eq(plant:IsEnabled(), false); plant:fire("OnMouseDown"); plant:Click(); eq(#client.posts, 0)
    buy:Click()
    event("COMMODITY_PRICE_UPDATED", 400, 3600)
    client.partial = true
    event("COMMODITY_SEARCH_RESULTS_UPDATED", other.id)
    wait(0.8)
    sends, quotes, confirms = #client.sent, #client.quotes, #client.confirms
    event("COMMODITY_PURCHASE_FAILED")
    rejected = lastAttempt()
    eq(scan.query.row, other); eq(scan.recheck.attemptID, rejected.id)
    eq(scan.auto, true); eq(plant:IsEnabled(), false)
    wait(0.39); eq(client.more, nil)
    wait(0.02); eq(client.more, other.id); eq(plant:IsEnabled(), false)
    wait(0.1); eq(#client.sent, sends)
    client.partial, client.throttled = false, true
    event("COMMODITY_SEARCH_RESULTS_ADDED", other.id)
    eq(scan.query, nil); eq(#client.sent, sends)
    wait(0.1); eq(plant:IsEnabled(), false); eq(#client.sent, sends)
    client.throttled = false; wait(0.1)
    eq(client.sent[sends + 1], watch.id); eq(scan.query.row, watch); eq(scan.auto, true)
    eq(plant:IsEnabled(), false); eq(#client.posts, 0)
    results()
    dispatch = recent().dispatch
    eq(dispatch.trigger, "purchase_failed"); eq(dispatch.firstCheckReady, false)
    eq(dispatch.addonWaitMs, 510); eq(dispatch.ahUnavailableMs, 200); eq(dispatch.deferredFrames, 4)
    eq(scan.match.quantity, 5); eq(scan.match.retry.attemptID, rejected.id)
    eq(#client.quotes, quotes); eq(#client.confirms, confirms)
    buy:Click(); eq(#client.quotes, quotes + 1); eq(client.quotes[quotes + 1][2], 5)
    event("COMMODITY_PRICE_UNAVAILABLE")
    wait(1.21); eq(#client.posts, 0)
    S.Stop()

    -- Logging off still applies the cooldown and recovers without emitting a trace.
    local newest = recent()
    SniperDB.logging = false
    confirm(9); sends = #client.sent
    event("COMMODITY_PURCHASE_FAILED")
    wait(0.49); eq(#client.sent, sends); wait(0.02)
    eq(client.sent[sends + 1], watch.id); eq(scan.recheck.dispatch, nil)
    databaseError(); wait(0.51); eq(#client.sent, sends + 2)
    results(); eq(recent(), newest)
    S.Stop()

    -- Don't report a partial measurement if logging was disabled during the wait.
    SniperDB.logging = true
    confirm(9); client.throttled = true
    event("COMMODITY_PURCHASE_FAILED"); SniperDB.logging = false; wait(0.01)
    SniperDB.logging, client.throttled = true, false
    wait(0.5); results()
    eq(recent().kind, "recheck"); eq(recent().dispatch, nil)
    S.Stop()
end
