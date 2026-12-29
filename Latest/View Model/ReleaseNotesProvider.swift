//
//  ReleaseNotesProvider.swift
//  Latest
//
//  Created by Max Langer on 04.03.22.
//  Copyright © 2022 Max Langer. All rights reserved.
//

import WebKit

/// Handles release notes conversion and loading.
///
/// The object provides release notes in a uniform representation and caches remote contents for faster access.
class ReleaseNotesProvider {

	typealias ReleaseNotes = Result<NSAttributedString, Error>

	private final class CachedNotes {
        let source: App.Update.ReleaseNotes
        let text: NSAttributedString

        init(source: App.Update.ReleaseNotes, text: NSAttributedString) {
            self.source = source
            self.text = text
        }
    }

    private let cache = NSCache<App, CachedNotes>()
	private var webContentLoader: WebContentLoader?
	private var requestID = UUID()

	deinit {
		webContentLoader?.cancel()
	}

	func cancel() {
		requestID = UUID()
		webContentLoader?.cancel()
		webContentLoader = nil
	}

	/// Provides release notes for the given app. Only the latest request may update the cache and UI.
	func releaseNotes(for app: App, with completion: @escaping (ReleaseNotes) -> Void) {
		cancel()

		// The first frame of a web page can be only a navigation shell.
        // WebKit manages HTTP caching. Always render the current document again.
        if let cached = cache.object(forKey: app), cached.source == app.releaseNotes {
            completion(.success(cached.text))
            return
        }

		let finish: (ReleaseNotes) -> Void = { [weak self, requestID] result in
			guard let self, self.requestID == requestID else { return }
			if case .success(let text) = result, let source = app.releaseNotes {
                switch source {
                case .url: break
                case .html, .encoded: self.cache.setObject(CachedNotes(source: source, text: text), forKey: app)
                }
            }
			completion(result)
		}

		switch app.releaseNotes {
		case .html(let html):
			ReleaseNotesConverter.convert(html: html, with: finish)
		case .url(let url):
			let loader = WebContentLoader()
			webContentLoader = loader
			loader.load(from: url, contentUpdateHandler: finish)
		case .encoded(let data):
			ReleaseNotesConverter.convert(data: data, with: finish)
		case nil:
			finish(.failure(app.error ?? LatestError.releaseNotesUnavailable))
		}
	}
}

/// Synchronous HTML import can block the main thread waiting for external resources.
enum ReleaseNotesConverter {
	private static let timeout: TimeInterval = 5

	static func convert(html: String, baseURL: URL? = nil, with completion: @escaping (Result<NSAttributedString, Error>) -> Void) {
		var options: [NSAttributedString.DocumentReadingOptionKey: Any] = [.timeout: timeout]
		options[.baseURL] = baseURL

		NSAttributedString.loadFromHTML(string: html, options: options) { string, _, error in
			DispatchQueue.main.async {
				if let string {
					completion(.success(string))
				} else {
					completion(.failure(error ?? LatestError.releaseNotesUnavailable))
				}
			}
		}
	}

	static func convert(data: Data, with completion: @escaping (Result<NSAttributedString, Error>) -> Void) {
		NSAttributedString.loadFromHTML(data: data, options: [.timeout: timeout]) { string, _, error in
			DispatchQueue.main.async {
				guard let string else {
					completion(.failure(error ?? LatestError.releaseNotesUnavailable))
					return
				}

				// HTML import collapses newlines in plain text. Preserve the original line breaks.
				if string.string.split(separator: "\n").count == 1 {
					completion(Result {
						try NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.plain], documentAttributes: nil)
					})
				} else {
					completion(.success(string))
				}
			}
		}
	}
}
