//
//  WeatherLocationSettingsView.swift
//  ErisCore
//
//  iOS ve macOS ayarlarında ortak "Hava durumu konumu" bölümü:
//  şehir arama (Open-Meteo) ve seçilen konumu kaydetme.
//

import SwiftUI

public struct WeatherLocationSettingsView: View {
    private let service: ExternalDataService
    private let onLocationChanged: (ErisWeatherLocation) -> Void

    @State private var current: ErisWeatherLocation
    @State private var query = ""
    @State private var results: [ErisWeatherLocation] = []
    @State private var isSearching = false
    @State private var searchedOnce = false
    @State private var searchTask: Task<Void, Never>?

    public init(
        service: ExternalDataService = .shared,
        onLocationChanged: @escaping (ErisWeatherLocation) -> Void = { _ in }
    ) {
        self.service = service
        self.onLocationChanged = onLocationChanged
        _current = State(initialValue: service.weatherLocation)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "location.fill")
                    .foregroundColor(ErisTheme.bronzeHighlight)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("HAVA DURUMU KONUMU")
                        .font(.caption).bold()
                        .foregroundColor(ErisTheme.bronzeHighlight)
                    Text(current.name)
                        .font(.subheadline)
                        .foregroundColor(ErisTheme.coldWhite)
                }
            }

            TextField("Şehir ara (ör. İzmir, Bodrum)", text: $query)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .onSubmit { search(now: true) }
                .onChange(of: query) { _, _ in search(now: false) }

            if isSearching {
                ProgressView().controlSize(.small)
            } else if searchedOnce && results.isEmpty && query.trimmingCharacters(in: .whitespaces).count >= 2 {
                Text("Sonuç bulunamadı.")
                    .font(.caption2)
                    .foregroundColor(ErisTheme.coldGray)
            }

            ForEach(results, id: \.self) { location in
                Button {
                    select(location)
                } label: {
                    HStack {
                        Text(location.name)
                            .foregroundColor(ErisTheme.coldWhite)
                            .multilineTextAlignment(.leading)
                        Spacer()
                        if location == current {
                            Image(systemName: "checkmark")
                                .foregroundColor(ErisTheme.listeningGreen)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Text("Hava ve deniz bilgisi Open-Meteo'dan bu konum için alınır. Konumun cihazdan çıkan tek bilgi bu koordinatlardır.")
                .font(.caption2)
                .foregroundColor(ErisTheme.coldGray)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(ErisTheme.bronzeAccent.opacity(0.2), lineWidth: 0.8))
        )
        .onDisappear { searchTask?.cancel() }
    }

    private func search(now: Bool) {
        searchTask?.cancel()
        let text = query
        guard text.trimmingCharacters(in: .whitespaces).count >= 2 else {
            results = []
            searchedOnce = false
            return
        }
        searchTask = Task { @MainActor in
            if !now {
                try? await Task.sleep(nanoseconds: 400_000_000)
                if Task.isCancelled { return }
            }
            isSearching = true
            let found = await service.searchLocations(query: text)
            if Task.isCancelled { return }
            results = found
            searchedOnce = true
            isSearching = false
        }
    }

    private func select(_ location: ErisWeatherLocation) {
        service.setWeatherLocation(location)
        current = location
        query = ""
        results = []
        searchedOnce = false
        onLocationChanged(location)
    }
}
