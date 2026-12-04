import Foundation
import Postbox
import SwiftSignalKit
import TelegramApi
import UIKit
import XCTest
@testable import TelegramCore

// MARK: NAGRAM — migrated WyGram policies through the new replay/confirmation paths.
// Temporary Postbox stores and the existing ScriptedServer; no account or real network.
final class WyGramMigrationTests: StateSyncTestCase {
    private func history() -> [WyGramArchivedMessage] {
        return self.fixture.wait(wygramMessageHistory(postbox: self.fixture.postbox)) ?? []
    }

    func testLiveEditThenDeleteRetainsBothVersionsThroughNagramReplay() throws {
        let user = self.seedUserChat(200)
        self.launchIdle()
        self.fixture.storeMessage(peerId: user, id: 10, timestamp: self.baseDate, authorId: user, text: "original")
        self.server.push(StateSyncApi.updates([
            .updateEditMessage(.init(message: StateSyncApi.privateMessage(id: 10, peerUserId: 200, fromUserId: 200, date: self.baseDate, text: "edited"), pts: 101, ptsCount: 1))
        ], users: [StateSyncApi.user(id: 200, firstName: "U200")], date: self.baseDate + 2, seq: 0))
        self.drainOperationQueue()
        XCTAssertEqual(self.fixture.message(self.messageId(user, 10))?.text, "edited")
        XCTAssertEqual(self.history().map(\.text), ["original"])

        self.server.push(StateSyncApi.updateShort(.updateDeleteMessages(.init(messages: [10], pts: 102, ptsCount: 1)), date: self.baseDate + 3))
        self.drainOperationQueue()
        let retained = try XCTUnwrap(self.fixture.message(self.messageId(user, 10)))
        XCTAssertEqual(retained.text, "edited")
        XCTAssertNotNil(retained.wygramHistoryAttribute?.deletedAt)
        XCTAssertEqual(retained.wygramHistoryAttribute?.hasPreviousVersions, true)
        XCTAssertEqual(Set(self.history().map(\.text)), Set(["original", "edited"]))
        XCTAssertEqual(Set(self.history().map(\.reason)), Set(["edited", "deleted"]))
        XCTAssertEqual(self.fixture.accountState()?.state?.pts, 102)
    }

    func testDisabledDeleteRetentionKeepsNativeReplayDeletion() {
        let user = self.seedUserChat(200)
        self.launchIdle()
        _ = self.fixture.wait(wygramUpdateMessageHistorySettings(postbox: self.fixture.postbox, settings: WyGramMessageHistorySettings(keepDeletedMessages: false, keepEditHistory: false, keepDisappearingPhotos: false)))
        self.fixture.storeMessage(peerId: user, id: 11, timestamp: self.baseDate, authorId: user, text: "remove normally")
        self.server.push(StateSyncApi.updateShort(.updateDeleteMessages(.init(messages: [11], pts: 101, ptsCount: 1)), date: self.baseDate + 2))
        self.drainOperationQueue()
        XCTAssertNil(self.fixture.message(self.messageId(user, 11)))
        XCTAssertTrue(self.history().isEmpty)
        XCTAssertEqual(self.fixture.accountState()?.state?.pts, 101)
    }

    func testOfflineConfirmationArchivesEditsAndPreservesMissingMessage() throws {
        let user = self.seedUserChat(200)
        let first = self.messageId(user, 12)
        let second = self.messageId(user, 13)
        self.fixture.storeMessage(peerId: user, id: 12, timestamp: self.baseDate, authorId: user, text: "offline original")
        self.fixture.storeMessage(peerId: user, id: 13, timestamp: self.baseDate, authorId: user, text: "offline deleted")
        let fresh = try XCTUnwrap(StoreMessage(apiMessage: StateSyncApi.privateMessage(id: 12, peerUserId: 200, fromUserId: 200, date: self.baseDate, text: "offline edit"), accountPeerId: StateSyncFixture.accountPeerId, peerIsForum: false))
        let postbox = self.fixture.postbox!
        let deleted = self.fixture.transaction { transaction -> [MessageId] in
            let versions = [first: transaction.getMessage(first)!.stableVersion, second: transaction.getMessage(second)!.stableVersion]
            return applyStoredMessageConfirmation(transaction: transaction, accountPeerId: StateSyncFixture.accountPeerId, mediaBox: postbox.mediaBox, confirmation: StoredMessageConfirmation(existing: [fresh], peers: AccumulatedPeers(), missing: Set([second])), versions: versions)
        }
        XCTAssertEqual(deleted, [])
        XCTAssertEqual(self.fixture.message(first)?.text, "offline edit")
        XCTAssertNotNil(self.fixture.message(second)?.wygramHistoryAttribute?.deletedAt)
        XCTAssertEqual(Set(self.history().map(\.text)), Set(["offline original", "offline deleted"]))
    }

    func testGhostSwitchesAreIndependentAndPersistInAccountPreferences() throws {
        let postbox = self.fixture.postbox!
        XCTAssertEqual(self.fixture.wait(wygramGhostModeSettings(postbox: postbox)), WyGramGhostModeSettings())
        _ = self.fixture.wait(wygramUpdateGhostModeSettings(postbox: postbox, { $0.hideReadReceipts = true }))
        _ = self.fixture.wait(wygramUpdateGhostModeSettings(postbox: postbox, { $0.hideOnline = true }))
        _ = self.fixture.wait(wygramUpdateGhostModeSettings(postbox: postbox, { $0.hideInputActivity = true }))
        let result = try XCTUnwrap(self.fixture.wait(wygramGhostModeSettings(postbox: postbox)))
        XCTAssertTrue(result.hideReadReceipts && result.hideOnline && result.hideInputActivity)
        XCTAssertFalse(result.hideStoryViews)
        let other = try StateSyncFixture(name: "wygram-other-account")
        XCTAssertEqual(other.wait(wygramGhostModeSettings(postbox: other.postbox)), WyGramGhostModeSettings())
        XCTAssertTrue(other.close())
        _ = self.fixture.wait(wygramUpdateGhostModeSettings(postbox: postbox, { $0.hideOnline = false }))
        let changed = try XCTUnwrap(self.fixture.wait(wygramGhostModeSettings(postbox: postbox)))
        XCTAssertFalse(changed.hideOnline)
        XCTAssertTrue(changed.hideReadReceipts && changed.hideInputActivity)
    }

    func testHiddenReadsCleanPendingSynchronizationWithoutNetworkReceipt() {
        let user = self.seedUserChat(200)
        self.launchIdle()
        let postbox = self.fixture.postbox!
        _ = self.fixture.wait(wygramUpdateGhostModeSettings(postbox: postbox, { $0.hideReadReceipts = true }))
        self.fixture.seedReadState(peerId: user, maxIncomingReadId: 10, maxOutgoingReadId: 0, maxKnownId: 10, count: 0)
        let before = self.server.requestNames
        let done = self.expectation(description: "suppressed read synchronization completes")
        let disposable = synchronizePeerReadState(network: self.network, postbox: postbox, stateManager: self.stateManager, peerId: user, push: true, validate: true).start(error: { _ in
            XCTFail("suppressed operation must not retry")
            done.fulfill()
        }, completed: { done.fulfill() })
        wait(for: [done], timeout: 10)
        disposable.dispose()
        XCTAssertEqual(self.server.requestNames, before)
    }

    func testHiddenTypingDoesNotSubmitActivityWhileCallSpeakingRemainsAllowed() {
        let user = self.seedUserChat(200)
        let postbox = self.fixture.postbox!
        _ = self.fixture.wait(wygramUpdateGhostModeSettings(postbox: postbox, { $0.hideInputActivity = true }))
        let before = self.server.requestNames
        let activity = PeerInputActivityRecord(activity: .typingText, updateId: 1)
        let stream = Signal<[PeerActivitySpace: [(PeerId, PeerInputActivityRecord)]], NoError>.single([PeerActivitySpace(peerId: user, category: .global): [(StateSyncFixture.accountPeerId, activity)]])
        let disposable = managedLocalTypingActivities(activities: stream, postbox: postbox, network: self.network, accountPeerId: StateSyncFixture.accountPeerId).start()
        Postbox.sharedQueue.sync {}
        self.server.flush()
        disposable.dispose()
        XCTAssertEqual(self.server.requestNames, before)
        let settings = WyGramGhostModeSettings(hideInputActivity: true)
        XCTAssertFalse(wygramGhostInputActivityAllowed(.typingText, settings: settings))
        XCTAssertTrue(wygramGhostInputActivityAllowed(nil, settings: settings))
        XCTAssertTrue(wygramGhostInputActivityAllowed(.speakingInGroupCall(timestamp: 1), settings: settings))
    }

    func testHiddenPeerReadManagerSettlesQueuedPushWithoutSendingReceipt() {
        let user = self.seedUserChat(200)
        self.launchIdle()
        let postbox = self.fixture.postbox!
        self.fixture.seedReadState(peerId: user, maxIncomingReadId: 10, maxOutgoingReadId: 0, maxKnownId: 10, count: 0)
        self.fixture.transaction { transaction in
            transaction.setNeedsIncomingReadStatePush(user, thenSync: false)
        }
        _ = self.fixture.wait(wygramUpdateGhostModeSettings(postbox: postbox, { $0.hideReadReceipts = true }))
        let before = self.server.requestNames
        let manager = managedSynchronizePeerReadStates(network: self.network, postbox: postbox, stateManager: self.stateManager).start()
        defer { manager.dispose() }
        self.fixture.eventually {
            let operation = self.fixture.wait(postbox.synchronizePeerReadStatesView() |> map { $0.operations[user] }) ?? nil
            return operation == nil
        }
        self.server.flush()
        XCTAssertEqual(self.server.requestNames, before)
    }

    func testHiddenThreadReadDoesNotCreatePendingReceipt() {
        let channel = self.seedChannel(300, pts: 10, storedMessageId: nil)
        let postbox = self.fixture.postbox!
        _ = self.fixture.wait(wygramUpdateGhostModeSettings(postbox: postbox, { $0.hideReadReceipts = true }))
        let pending = self.fixture.transaction { transaction -> [PendingThreadReads.Item] in
            addPendingThreadRead(transaction: transaction, peerId: channel, threadId: 5, maxId: 20)
            return transaction.getPreferencesEntry(key: PreferencesKeys.pendingThreadReads)?.get(PendingThreadReads.self)?.items ?? []
        }
        XCTAssertEqual(pending, [])
    }

    func testHiddenThreadReadManagerSettlesPreviouslyQueuedReceipt() {
        self.launchIdle()
        let channel = self.seedChannel(300, pts: 10, storedMessageId: nil)
        let postbox = self.fixture.postbox!
        self.fixture.transaction { transaction in
            addPendingThreadRead(transaction: transaction, peerId: channel, threadId: 5, maxId: 20)
        }
        _ = self.fixture.wait(wygramUpdateGhostModeSettings(postbox: postbox, { $0.hideReadReceipts = true }))
        let before = self.server.requestNames
        let manager = managedThreadReadPushes(postbox: postbox, network: self.network, stateManager: self.stateManager).start()
        defer { manager.dispose() }
        self.fixture.eventually {
            return self.fixture.transaction { transaction -> Bool in
                return (transaction.getPreferencesEntry(key: PreferencesKeys.pendingThreadReads)?.get(PendingThreadReads.self)?.items ?? []).isEmpty
            } ?? false
        }
        self.server.flush()
        XCTAssertEqual(self.server.requestNames, before)
    }

    func testCompleteTimedPhotoSurvivesExpirationAndUsesDataPartAfterCacheRemoval() throws {
        let user = self.seedUserChat(200)
        let id = self.messageId(user, 20)
        let postbox = self.fixture.postbox!
        let jpeg = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).image { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
        }.jpegData(compressionQuality: 1.0)!
        let resource = LocalFileMediaResource(fileId: 9020, size: Int64(jpeg.count))
        postbox.mediaBox.storeResourceData(resource.id, data: jpeg, synchronous: true)
        let photo = TelegramMediaImage(imageId: MediaId(namespace: Namespaces.Media.CloudImage, id: 9020), representations: [TelegramMediaImageRepresentation(dimensions: PixelDimensions(width: 32, height: 32), resource: resource, progressiveSizes: [], immediateThumbnailData: nil)], immediateThumbnailData: nil, reference: nil, partialReference: nil, flags: [])
        let initial = StoreMessage(id: id, customStableId: nil, globallyUniqueId: nil, groupingKey: nil, threadId: nil, timestamp: self.baseDate, flags: [.Incoming], tags: [], globalTags: [], localTags: [], forwardInfo: nil, authorId: user, text: "timed", attributes: [AutoclearTimeoutMessageAttribute(timeout: 3, countdownBeginTime: nil)], media: [photo])
        self.fixture.transaction { transaction in
            _ = transaction.addMessages([initial], location: .Random)
            _internal_expireMessage(transaction: transaction, mediaBox: postbox.mediaBox, messageId: id, isRemove: false)
            _internal_expireMessage(transaction: transaction, mediaBox: postbox.mediaBox, messageId: id, isRemove: true)
        }
        let retained = try XCTUnwrap(self.fixture.message(id))
        XCTAssertNotNil(retained.wygramRetainedPhotoAttribute)
        XCTAssertNil(retained.minAutoremoveOrClearTimeout)
        let retainedImage = try XCTUnwrap(retained.media.first as? TelegramMediaImage)
        let local = try XCTUnwrap(retainedImage.representations.first?.resource as? LocalFileMediaResource)
        XCTAssertEqual(retainedImage.imageId.namespace, Namespaces.Media.LocalImage)
        let path = wygramRetainedPhotoPath(mediaBox: postbox.mediaBox, resource: local)
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: path)), jpeg)
        let _ = self.fixture.wait(postbox.mediaBox.removeCachedResources([resource.id, local.id], force: true))
        let signal = try XCTUnwrap(wygramFetchRetainedPhoto(mediaBox: postbox.mediaBox, resource: local))
        let received = expectation(description: "complete retained bytes after cache cleanup")
        var contents: Data?
        let disposable = signal.start(next: { result in
            if case let .dataPart(_, data, range, complete) = result, complete {
                contents = data.subdata(in: Int(range.lowerBound) ..< Int(range.upperBound))
                received.fulfill()
            }
        }, error: { _ in XCTFail("retained photo failed to load"); received.fulfill() })
        wait(for: [received], timeout: 10)
        disposable.dispose()
        XCTAssertEqual(contents, jpeg)
    }
}
