import SwiftUI
import WidgetKit

private let autoRefreshInterval: Duration = .seconds(30)

struct TrainsView: View {
    var isSelected = true
    @Binding var openedStation: String?
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("bartist.autoRefresh") private var autoRefresh = true
    @Environment(\.isWideLandscape) private var wideLandscape
    @State private var store = TrainStore()
    @State private var foldDivides = false

    var body: some View {
        NavigationStack {
            trainsPane
                .toolbar(.hidden, for: .navigationBar)
                .sheet(isPresented: $store.pickerOpen) {
                    StationPickerView(store: store, openedStation: $openedStation)
                }
                .task(id: isSelected) {
                    guard isSelected else { return }
                    if store.stations.isEmpty {
                        await store.load()
                    } else {
                        await store.refreshDepartures()
                    }
                }
                .onChange(of: openedStation, initial: true) { _, code in
                    guard let code else { return }
                    store.selectStation(code)
                    Task {
                        if store.stations.isEmpty {
                            await store.load()
                        } else {
                            await store.refreshDepartures()
                        }
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    guard phase == .active, !store.stations.isEmpty else { return }
                    Task { await store.refreshDepartures() }
                }
                .task(id: isSelected && scenePhase == .active && autoRefresh) {
                    guard isSelected, scenePhase == .active, autoRefresh else { return }
                    while !Task.isCancelled {
                        do {
                            try await Task.sleep(for: autoRefreshInterval)
                        } catch {
                            return
                        }
                        await store.refreshDepartures()
                    }
                }
        }
    }

    @ViewBuilder
    private var trainsPane: some View {
        if #available(iOS 27.1, *) {
            ArrangementView {
                trainsList
                    .modifier(PhoneWidthWhenFlat(enabled: !foldDivides))
            } secondary: {
                MapView(showsNavigation: false)
            }
            .arrangementViewStyle(.split.axes(.horizontal))
            .background {
                GeometryReader { proxy in
                    let divided = !proxy.reservedRegions(kind: .division).isEmpty
                    Color.clear
                        .onChange(of: divided, initial: true) { _, next in
                            foldDivides = next
                        }
                }
            }
        } else {
            trainsList
        }
    }

    private var trainsList: some View {
        VStack(alignment: .leading, spacing: 0) {
            trainsHeader
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if !store.status.isEmpty, store.destinations.isEmpty {
                        Text(store.status)
                            .foregroundStyle(Palette.muted)
                            .padding(.horizontal, 4)
                    }

                    LazyVStack(spacing: 10) {
                        ForEach(store.destinations) { destination in
                            DestinationRow(destination: destination)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(Palette.card, in: RoundedRectangle(cornerRadius: 10))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .strokeBorder(Palette.line, lineWidth: 1)
                                )
                        }
                    }
                }
                .padding(12)
            }
            .scrollBounceBehavior(.always)
            .accessibilityIdentifier(store.trainsIdentifier)
            .refreshable {
                await Task { await store.refreshDepartures() }.value
            }
            .safeAreaInset(edge: .top, spacing: 8) {
                Button {
                    store.pickerOpen = true
                } label: {
                    Text(store.selectedName)
                        .font(.title2)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                }
                .controlSize(.large)
                .nativeChip()
                .accessibilityIdentifier("selected-station")
                .padding(.horizontal, 16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.background.ignoresSafeArea())
    }

    private var trainsHeader: some View {
        ZStack {
            BrandTitle(title: "Trains", showsIcon: !wideLandscape)
                .frame(maxWidth: .infinity, alignment: wideLandscape ? .center : .leading)
            HStack(spacing: 8) {
                Spacer(minLength: 8)
                Button {
                    Task { await store.refreshDepartures() }
                } label: {
                    if store.loading {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .nativeChip()
                .disabled(store.loading)
                .accessibilityLabel("Refresh")
            }
        }
    }
}

private struct DestinationRow: View {
    let destination: Destination

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            Text(destination.code)
                .font(.title2)
                .foregroundStyle(Palette.blueDark)
                .frame(minWidth: 58, alignment: .leading)
                .padding(.top, 2)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(destination.trains.enumerated()), id: \.offset) { _, train in
                        TrainChip(train: train)
                    }
                }
            }
        }
    }
}

private struct TrainChip: View {
    let train: Train
    @AppStorage(BartSettings.colorTrainsKey, store: BartSettings.sharedDefaults) private var colorTrains = true

    var body: some View {
        let showColor = colorTrains && !train.color.isEmpty
        let line = Palette.bartLine(train.color)
        VStack(alignment: .leading, spacing: 2) {
            Text("\(train.length)-car")
                .foregroundStyle(Palette.text)
            Text(ArrivalText.display(train.minutes))
                .foregroundStyle(Palette.muted)
        }
        .font(.body)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Palette.row.overlay(showColor ? line.opacity(0.14) : Color.clear))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(showColor ? line.opacity(0.75) : Palette.line, lineWidth: 1)
        }
    }
}

private struct StationPickerView: View {
    @Bindable var store: TrainStore
    @Binding var openedStation: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List(store.stations) { station in
                    Button {
                        openedStation = station.code
                        dismiss()
                    } label: {
                        HStack {
                            Text(station.name)
                                .foregroundStyle(.primary)
                            Spacer()
                            if station.code == store.selectedCode {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                    .id(station.code)
                    .accessibilityIdentifier("station-\(station.code)")
                }
                .accessibilityIdentifier("station-picker")
                .navigationTitle("Select a station")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Back") { dismiss() }
                    }
                }
                .task {
                    try? await Task.sleep(for: .milliseconds(50))
                    proxy.scrollTo(store.selectedCode, anchor: .center)
                }
            }
        }
    }
}

@MainActor
@Observable
final class TrainStore {
    var stations: [Station] = []
    var selectedCode: String = BartSettings.loadSelectedStation()
    var destinations: [Destination] = []
    var status = ""
    var loading = false
    var pickerOpen = false

    var selectedName: String {
        stations.first { $0.code == selectedCode }?.name ?? "Select a station"
    }

    var trainsIdentifier: String {
        destinations.isEmpty && status.isEmpty ? "trains-loading" : "trains-ready"
    }

    func load() async {
        do {
            stations = try await BartAPI.loadStations()
            if !stations.contains(where: { $0.code == selectedCode }) {
                selectedCode = BartAPI.defaultStation
            }
            await refreshDepartures()
        } catch {
            status = "Could not load stations."
        }
    }

    func refreshDepartures() async {
        loading = true
        defer { loading = false }
        do {
            let next = try await BartAPI.loadDepartures(code: selectedCode)
            destinations = next
            status = next.isEmpty ? "No trains at this time." : ""
            WidgetCenter.shared.reloadTimelines(ofKind: BartSettings.widgetKind)
        } catch is CancellationError {
            return
        } catch {
            destinations = []
            status = "Could not load departures."
        }
    }

    func selectStation(_ code: String) {
        selectedCode = code
        BartSettings.saveSelectedStation(code)
        pickerOpen = false
    }
}
