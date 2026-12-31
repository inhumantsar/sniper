return function(S, client, eq)
    local event, wait = client.event, client.wait
    local db, ah = SniperDB, C_AuctionHouse
    local id = 150011
    local saved = { money = client.money, items = db.items, minQty = db.minQty, logging = db.logging }
    local confirm = ah.ConfirmCommoditiesPurchase
    S.ReplaceWatches({ { id = id, name = "Settlement test", icon = 1, enabled = true, price = 500 } })
    db.minQty, client.money = nil, 10000
    client.commodities[id] = { { itemID = id, quantity = 2, unitPrice = 100, numOwnerItems = 0 } }

    local function buy()
        S.Start(false); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", id)
        SniperBuyButton:Click()
        local attempt = db.attempts[#db.attempts]
        eq(attempt.stage, "quote")
        return attempt
    end
    local function latest()
        local log = db.debugLog
        return log and log.entries[(log.next - 2) % 1000 + 1]
    end
    local function quote()
        event("COMMODITY_PRICE_UPDATED", 150, 300)
        local record = latest()
        eq(record.kind, "settlement")
        return record
    end
    local function money(delta)
        client.money = client.money + delta
        event("PLAYER_MONEY")
    end

    -- No debug or gold observation when disabled; ordinary purchase tracking remains.
    db.logging = false
    local previous = latest()
    local disabled = buy()
    event("COMMODITY_PRICE_UPDATED", 150, 300)
    money(-300); event("COMMODITY_PURCHASE_SUCCEEDED")
    eq(disabled.status, "success"); eq(#disabled.events, 2); eq(latest(), previous)
    eq(db.history[#db.history].total, 300)

    db.logging = true
    client.money = 10000
    local attempt = buy()
    money(-1) -- Quote is not yet approved; this should not be a money sample.
    ah.ConfirmCommoditiesPurchase = function(...)
        confirm(...)
        money(-200) -- Deliberately matches the preview, not the approved quote.
    end
    local record = quote()
    ah.ConfirmCommoditiesPurchase = confirm
    eq(record.attemptID, attempt.id); eq(record.quantity, 2)
    eq(record.previewTotal, 200); eq(record.currentTotal, 200); eq(record.quoteTotal, 300)
    eq(record.confirmBefore.money, 9999); eq(record.confirmBefore.delta, 0)
    eq(record.confirmAfter.money, 9799); eq(record.confirmAfter.delta, -200); eq(record.confirmCallOK, true)
    eq(#record.moneyUpdates, 1); eq(record.moneyUpdates[1].money, 9799)
    eq(record.moneyUpdates[1].delta, -200); eq(#attempt.events, 1)
    event("AUCTION_HOUSE_PURCHASE_COMPLETED", 0) -- Observed alongside real commodity successes.
    eq(record.competingEvent, nil)
    wait(0.25); event("COMMODITY_PURCHASE_SUCCEEDED")
    eq(attempt.status, "success"); eq(record.status, "success")
    eq(record.unkeyedSuccess.money, 9799); eq(record.unkeyedSuccess.timeMs - record.confirmBefore.timeMs, 250)
    eq(record.keyedReceipt, nil); eq(db.history[#db.history].total, 300)
    event("AUCTION_HOUSE_CLOSED")
    wait(0.25); money(25)
    event("COMMODITY_PURCHASED", id, 2)
    eq(record.keyedReceipt.money, 9824); eq(record.keyedReceipt.delta, -175)
    eq(record.keyedReceipt.timeMs - record.resultTimeMs, 250)
    eq(record.moneyUpdates[2].delta, -175)
    wait(2); money(-40); eq(#record.moneyUpdates, 2)
    event("AUCTION_HOUSE_SHOW"); wait(0)

    -- An external quote can concern the same item and quantity. Matching event
    -- arguments are useful evidence but do not prove that the observed gold was spent here.
    local overlap = buy()
    local overlappingRecord = quote()
    ah.StartCommoditiesPurchase(id, 2)
    eq(overlappingRecord.competingEvent.event, "OTHER_QUOTE")
    event("COMMODITY_PURCHASE_SUCCEEDED"); eq(overlap.status, "pending")
    event("COMMODITY_PURCHASED", id, 1); eq(overlappingRecord.keyedReceipt, nil)
    event("COMMODITY_PURCHASED", id, 2); eq(overlap.status, "success")
    eq(overlappingRecord.keyedReceipt.delta, 0)
    for _ = 1, 10 do money(-1) end
    eq(#overlappingRecord.moneyUpdates, 8); eq(overlappingRecord.moneyUpdatesDropped, 2)
    eq(overlappingRecord.moneyUpdates[8].delta, -8)

    -- Next BUY interrupts the window before two seconds have elapsed; slippage does
    -- not create a new settlement record because confirmation was never dispatched.
    local rejected = buy()
    money(1); eq(overlappingRecord.moneyUpdatesDropped, 2)
    event("COMMODITY_PRICE_UPDATED", 510, 1020)
    eq(rejected.reason, "slippage"); eq(latest().kind, "result"); eq(latest().calls[2].api, "CancelCommoditiesPurchase")

    local failed = buy()
    ah.ConfirmCommoditiesPurchase = function() error("confirmation threw", 0) end
    event("COMMODITY_PRICE_UPDATED", 150, 300)
    ah.ConfirmCommoditiesPurchase = confirm
    local log = db.debugLog
    local failureRecord = log.entries[(log.next - 3) % 1000 + 1]
    eq(failureRecord.kind, "settlement"); eq(failureRecord.attemptID, failed.id)
    eq(failureRecord.confirmCallOK, false); eq(failureRecord.confirmAfter.delta, 0)
    eq(failureRecord.status, "failed"); eq(failureRecord.reason, "confirm_error")
    money(1); eq(#failureRecord.moneyUpdates, 1)
    db.logging = false
    money(1); eq(#failureRecord.moneyUpdates, 1)
    db.logging = true
    money(1); eq(#failureRecord.moneyUpdates, 1)

    local unknown = buy()
    local unknownRecord = quote()
    wait(13); eq(unknown.status, "unknown"); eq(unknownRecord.reason, "receipt_timeout")
    money(-1); eq(#unknownRecord.moneyUpdates, 1)
    wait(1.25); event("COMMODITY_PURCHASED", id, 2); money(-1)
    eq(unknownRecord.keyedReceipt, nil); eq(#unknownRecord.moneyUpdates, 1)

    S.ReplaceWatches(saved.items)
    S.Stop()
    db.minQty, db.logging, client.money = saved.minQty, saved.logging, saved.money
end
