//
//  FaceTrackingManager.swift
//  Recipes
//
//  Created by Eliott on 28-12-2025.
//

import ARKit
import os

/// Recognizes winks, an open mouth and raised eyebrows with the front camera, for hands-free
/// cooking.
@MainActor @Observable
final class FaceTrackingManager: NSObject {
  enum Gesture {
    case leftWink, rightWink, openMouth, raisedEyebrows
  }

  /// Whether the device has a TrueDepth camera.
  static let isSupported = ARFaceTrackingConfiguration.isSupported

  var isTracking: Bool { session != nil }

  private var session: ARSession?
  @ObservationIgnored private var onGesture: ((Gesture) -> Void)?
  @ObservationIgnored private var lastWink = Date.distantPast
  @ObservationIgnored private var lastOpenMouth = Date.distantPast
  @ObservationIgnored private var eyebrowsRaisedSince: Date?
  @ObservationIgnored private var lastRaisedEyebrows = Date.distantPast

  func start(onGesture: @escaping (Gesture) -> Void) {
    guard Self.isSupported, session == nil else { return }
    self.onGesture = onGesture

    let configuration = ARFaceTrackingConfiguration()
    configuration.isLightEstimationEnabled = false
    let session = ARSession()
    session.delegate = self
    session.run(configuration, options: .resetTracking)
    self.session = session
  }

  func stop() {
    session?.pause()
    session = nil
    onGesture = nil
  }

  /// Amounts go from 0 to 1. ARKit's eyes are mirrored compared to what the user sees.
  private func detectGesture(
    leftBlink: Float, rightBlink: Float, jawOpen: Float, browsUp: Float
  ) {
    let minimumInterval: TimeInterval = 0.5
    let now = Date.now

    // Raised eyebrows start a timer, so they have to be held, which a passing expression or
    // talking doesn't do, and they count once until lowered.
    if browsUp >= 0.6 {
      let since = eyebrowsRaisedSince ?? now
      eyebrowsRaisedSince = since
      if now.timeIntervalSince(since) >= 0.5, now.timeIntervalSince(lastRaisedEyebrows) >= 2,
        lastRaisedEyebrows < since
      {
        lastRaisedEyebrows = now
        onGesture?(.raisedEyebrows)
      }
      return
    }
    eyebrowsRaisedSince = nil

    if jawOpen >= 0.5 {
      guard now.timeIntervalSince(lastOpenMouth) >= minimumInterval else { return }
      lastOpenMouth = now
      onGesture?(.openMouth)
      return
    }

    let wink: Gesture? =
      if leftBlink >= 0.7 && rightBlink <= 0.3 {
        .rightWink
      } else if rightBlink >= 0.7 && leftBlink <= 0.3 {
        .leftWink
      } else {
        nil
      }
    guard let wink, now.timeIntervalSince(lastWink) >= minimumInterval else { return }
    lastWink = now
    onGesture?(wink)
  }
}

extension FaceTrackingManager: ARSessionDelegate {
  nonisolated func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
    guard let shapes = anchors.lazy.compactMap({ $0 as? ARFaceAnchor }).first?.blendShapes,
      let leftBlink = shapes[.eyeBlinkLeft]?.floatValue,
      let rightBlink = shapes[.eyeBlinkRight]?.floatValue,
      let jawOpen = shapes[.jawOpen]?.floatValue,
      let browInnerUp = shapes[.browInnerUp]?.floatValue,
      let browOuterUpLeft = shapes[.browOuterUpLeft]?.floatValue,
      let browOuterUpRight = shapes[.browOuterUpRight]?.floatValue
    else { return }
    // Both the middle and the outer ends, so that a frown or one raised eyebrow doesn't count.
    let browsUp = min(browInnerUp, (browOuterUpLeft + browOuterUpRight) / 2)
    Task { @MainActor in
      detectGesture(
        leftBlink: leftBlink, rightBlink: rightBlink, jawOpen: jawOpen, browsUp: browsUp)
    }
  }

  nonisolated func session(_ session: ARSession, didFailWithError error: any Error) {
    logger.error("Face tracking failed: \(error)")
    Task { @MainActor in stop() }
  }
}

private let logger = Logger(subsystem: Constants.bundleID, category: "FaceTracking")
