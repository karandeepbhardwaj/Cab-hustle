import MapKit
import SwiftUI

struct TripMap: View {
    let pickup: Place?
    let destination: Place?
    let bottomInset: CGFloat

    @State private var camera: MapCameraPosition = .automatic
    @State private var route: MKRoute?

    private struct Ends: Hashable {
        let pickup, destination: Place?
    }

    var body: some View {
        Map(position: $camera, interactionModes: []) {
            if let route {
                MapPolyline(route.polyline)
                    .stroke(.linearGradient(colors: [Theme.mint, Theme.aurora[2]], startPoint: .leading, endPoint: .trailing),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            if let pickup {
                Annotation(pickup.name, coordinate: pickup.coordinate) {
                    Circle().fill(.white).frame(width: 12, height: 12)
                        .padding(4).background(.black, in: .circle)
                }
                .annotationTitles(.hidden)
            }
            if let destination {
                Annotation(destination.name, coordinate: destination.coordinate) {
                    RoundedRectangle(cornerRadius: 3).fill(Theme.mint).frame(width: 12, height: 12)
                        .padding(4).background(.black, in: .rect(cornerRadius: 6))
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        .mapControlVisibility(.hidden)
        .safeAreaPadding(.bottom, bottomInset)
        .accessibilityHidden(true)
        .task(id: Ends(pickup: pickup, destination: destination)) {
            route = nil
            frame()
            guard let pickup, let destination else { return }
            let request = MKDirections.Request()
            request.source = MKMapItem(placemark: MKPlacemark(coordinate: pickup.coordinate))
            request.destination = MKMapItem(placemark: MKPlacemark(coordinate: destination.coordinate))
            request.transportType = .automobile
            let found = try? await MKDirections(request: request).calculate().routes.first
            guard !Task.isCancelled, let found else { return }
            withAnimation(.smooth) { route = found }
            frame()
        }
    }

    private func frame() {
        withAnimation(.smooth(duration: 0.9)) {
            if let pickup, let destination {
                var rect = route?.polyline.boundingMapRect ?? .null
                for place in [pickup, destination] {
                    rect = rect.union(MKMapRect(origin: MKMapPoint(place.coordinate), size: .init(width: 1, height: 1)))
                }
                camera = .rect(rect.insetBy(dx: -rect.width * 0.25 - 1500, dy: -rect.height * 0.25 - 1500))
            } else {
                let centre = (pickup ?? destination)?.coordinate ?? City.toronto.coordinate
                camera = .region(.init(center: centre, latitudinalMeters: 5000, longitudinalMeters: 5000))
            }
        }
    }
}
