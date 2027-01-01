return function(S, client, eq)
    local match, tracking = 150003, 150004
    local watch = { id = match, name = "Freshness", icon = 1, enabled = true, price = 500 }
    client.commodities[match] = { { itemID = match, quantity = 2, unitPrice = 400, numOwnerItems = 0 } }
    client.commodities[tracking] = { { itemID = tracking, quantity = 1, unitPrice = 400, numOwnerItems = 0 } }
    local minQty, money = SniperDB.minQty, client.money
    SniperDB.minQty, client.money = nil, 10000
    local wait, event = client.wait, client.event
    local sent, quotes = #client.sent, #client.quotes
    local function dispatched(id)
        sent = sent + 1
        eq(#client.sent, sent); eq(client.sent[sent], id)
    end
    local function result(id)
        event("COMMODITY_SEARCH_RESULTS_UPDATED", id)
    end

    -- One watch: overlap response time while preserving the first second for BUY.
    S.ReplaceWatches({ watch })
    S.Start(true)
    wait(1.19); eq(#client.sent, sent)
    wait(0.02); dispatched(match)
    wait(0.45); result(match)
    local displayed = S.scan.match
    wait(0.99); eq(#client.sent, sent)
    client.throttled = true
    wait(0.02); eq(#client.sent, sent)
    client.throttled = false
    wait(0.01); dispatched(match)
    eq(S.scan.match, displayed); eq(SniperBuyButton:IsEnabled(), true)

    -- Pages keep the original delay. The refresh floor uses the final page request.
    client.partial, client.more = true, nil
    result(match)
    wait(1.19); eq(client.more, nil)
    wait(0.02); eq(client.more, match); eq(#client.sent, sent)
    eq(S.scan.match, displayed); eq(#client.quotes, quotes)
    client.partial = false
    wait(0.05); event("COMMODITY_SEARCH_RESULTS_ADDED", match)
    eq(S.scan.match.seenAt, GetTime())
    wait(1.13); eq(#client.sent, sent)
    wait(0.03); dispatched(match)

    -- Two watches: scan order is stable; only the displayed commodity gets the shorter wait.
    S.ReplaceWatches({ watch, { id = tracking, name = "Tracker", icon = 1, enabled = true } })
    S.Start(true)
    wait(1.21); dispatched(match)
    wait(0.45); result(match)
    wait(1.19); eq(#client.sent, sent)
    wait(0.02); dispatched(tracking)
    wait(0.55); result(tracking)
    wait(0.64); eq(#client.sent, sent)
    wait(0.02); dispatched(match)
    eq(#client.quotes, quotes)
    SniperBuyButton:fire("OnMouseDown"); SniperBuyButton:Click() -- Immediate even during refresh.
    eq(#client.quotes, quotes + 1); eq(client.quotes[quotes + 1][1], match)
    event("COMMODITY_PRICE_UNAVAILABLE")
    wait(1.19); eq(#client.sent, sent)
    wait(0.02); dispatched(tracking)

    -- A different watch's search can finish after a purchase. Its refresh
    -- must not undercut the cooldown set by the purchase receipt.
    watch.limit = 1
    S.ReplaceWatches({ watch, { id = tracking, name = "Backup", icon = 1, enabled = true, price = 500 } })
    S.Start(true)
    wait(1.21); dispatched(match); result(match)
    wait(1.21); dispatched(tracking)
    wait(0.30); client.key()
    eq(#client.quotes, quotes + 2)
    event("COMMODITY_PRICE_UPDATED", 400, 400)
    event("COMMODITY_PURCHASED", match, 1)
    eq(watch.limit, 0)
    wait(0.05); result(tracking)
    wait(1.10); eq(#client.sent, sent)
    wait(0.06); dispatched(tracking)
    watch.limit = nil

    -- A direct post does not consume a scheduled search slot. The refresh
    -- waits for its receipt, then proceeds without an extra 1.2 second delay.
    S.ReplaceWatches({ watch })
    S.Start(true)
    wait(1.21); dispatched(match)
    wait(0.45); result(match)
    local lure = client.find("Button", "Post 1x @ 5s: Freshness")
    local bag, posts = client.bag, #client.posts
    client.bag = { { itemID = match, kind = 2, guid = "fresh", hyperlink = watch.name } }
    client.event("BAG_UPDATE_DELAYED")
    lure:fire("OnMouseDown"); lure:Click(); eq(#client.posts, posts + 1)
    wait(1.05); eq(#client.sent, sent)
    event("AUCTION_HOUSE_AUCTION_CREATED", 999); wait(0); dispatched(match)
    eq(#client.posts, posts + 1); client.bag = bag

    S.Start(false)
    wait(1.21); dispatched(match); result(match)
    wait(5); eq(#client.sent, sent); eq(#client.quotes, quotes + 2)
    client.key() -- Age does not gate even an old manual match.
    eq(#client.quotes, quotes + 3); eq(client.quotes[quotes + 3][1], match)
    event("COMMODITY_PRICE_UNAVAILABLE")
    S.Stop()

    -- Normal checks and pages use milliseconds; readiness still gates a zero delay.
    SniperDB.checkDelayMs = 650
    S.Start(false); wait(0.64); eq(#client.sent, sent); wait(0.02); dispatched(match)
    client.partial, client.more = true, nil
    result(match); wait(0.64); eq(client.more, nil); wait(0.02); eq(client.more, match)
    client.partial = false; result(match); S.Stop()
    SniperDB.checkDelayMs = 0
    client.throttled = true; S.Start(true); wait(0); eq(#client.sent, sent)
    client.throttled = false; wait(0); dispatched(match); S.Stop()

    -- Auto refresh uses the configured request spacing, not the default 1.2 s.
    SniperDB.checkDelayMs = 1750
    S.Start(true); wait(1.74); eq(#client.sent, sent); wait(0.02); dispatched(match)
    wait(0.4); result(match); wait(1.34); eq(#client.sent, sent)
    wait(0.02); dispatched(match); S.Stop()
    SniperDB.checkDelayMs = nil
    SniperDB.minQty, client.money = minQty, money
end
