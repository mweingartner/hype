import Foundation

/// A part on a card or background — button, field, shape, or webpage.
public struct Part: Identifiable, Codable, Sendable {
    public var id: UUID
    public var partType: PartType

    // Ownership (one must be set)
    public var cardId: UUID?
    public var backgroundId: UUID?

    // Identity
    public var name: String
    public var sortKey: String
    /// Optional flat authoring group membership. Parts with the same
    /// groupId are selected, moved, resized, and arranged as one unit
    /// in edit mode while still rendering and scripting as independent
    /// Hype parts. Nil means the part is not grouped.
    public var groupId: UUID?

    // Geometry
    public var left: Double
    public var top: Double
    public var width: Double
    public var height: Double
    /// Rotation in degrees, clockwise, applied around the part's
    /// centre. Settable and readable via HypeTalk as
    /// `the rotation of <part>` / `set the rotation of <part> to N`.
    ///
    /// Currently only honoured by the shape and image renderers —
    /// rotating buttons, fields, and other interactive parts
    /// would break hit-testing and native-control overlays so
    /// those types ignore the value. The field still lives on
    /// every Part for uniform get/set, and `0` (the default) is
    /// equivalent to "not rotated".
    public var rotation: Double

    // State
    public var visible: Bool
    public var enabled: Bool
    public var hilite: Bool
    public var autoHilite: Bool

    // Text
    public var textContent: String
    public var textFont: String
    public var textSize: Double
    public var textStyle: String  // "plain", "bold", "italic", etc.
    public var textAlign: TextAlignment
    /// Foreground (font) color for any text rendered by this part.
    /// Stored as a hex string (`"#RRGGBB"` / `"#RRGGBBAA"`) when set
    /// explicitly; the empty string `""` means "auto" — renderers
    /// pick a contrast-aware color from the resolved fill so labels
    /// stay readable independent of system appearance. Most parts
    /// that don't draw user text (shapes, images, etc.) ignore this
    /// field, but it's safe to set on any part for future-proofing.
    public var fontColor: String

    /// Optional help bubble shown on hover in browse mode. Shown as
    /// a native `NSToolTip` (the same mechanism every macOS app
    /// uses). Empty string means "no help bubble for this part".
    /// Multi-line is supported — embed `\n` for line breaks; the
    /// system tooltip wraps long lines automatically.
    public var helpText: String

    // Button-specific
    public var buttonStyle: ButtonStyle
    public var showName: Bool
    public var iconId: UUID?
    // Deprecated: `family` is kept for backward compatibility with
    // older .hype documents but is no longer used by any renderer
    // or click handler.
    public var family: Int
    /// Newline-separated list of items for popup buttons. First item is the selected value.
    public var popupItems: String

    // Field-specific
    public var fieldStyle: FieldStyle
    public var lockText: Bool
    public var dontWrap: Bool
    public var wideMargins: Bool
    public var richText: Bool
    /// Whether the enterKey event is enabled for this field.
    public var enterKeyEnabled: Bool
    public var htmlContent: String

    // Shape-specific
    public var shapeType: ShapeType
    public var fillColor: String  // hex color
    public var strokeColor: String
    public var strokeWidth: Double
    public var cornerRadius: Double
    public var pathData: [PathPoint]

    // Webpage-specific
    public var url: String
    public var urlSourceFieldId: UUID?

    // Video-specific
    public var videoURL: String
    public var videoCurrentTime: Double
    public var videoDuration: Double
    public var videoPlayRate: Double
    public var videoAssetRef: AssetRef?
    public var videoAutoplay: Bool
    public var videoLoop: Bool
    public var videoVolume: Double

    // Chart-specific
    public var chartData: String  // JSON-encoded ChartConfig

    // Image-specific
    public var imageData: Data?
    public var invertOnClick: Bool
    /// When the part's image is an animated GIF, controls whether
    /// playback starts automatically. Ignored for static JPEG/PNG.
    /// Defaults to `true` so newly added GIFs animate without
    /// explicit opt-in.
    public var animated: Bool
    /// When `true`, the renderer treats the image's dominant
    /// corner-pixel color as transparent (alpha=0) so whatever is
    /// behind the image shows through. Useful for JPGs and indexed
    /// GIFs whose "background" is a solid color rather than
    /// genuine alpha.
    ///
    /// PNGs with a real alpha channel always honor that channel
    /// regardless of this flag — so a PNG with semi-transparent
    /// edges still draws correctly when this is `false`.
    ///
    /// Default `false` so newly added images render exactly as
    /// they did before this property existed (and as their pixel
    /// data dictates).
    public var transparentBackground: Bool

    // SpriteKit scene-specific
    public var sceneSpec: String  // JSON-encoded SceneSpec or SpriteAreaSpec

    // Calendar-specific
    /// Currently-selected date as ISO 8601 (yyyy-MM-dd). Empty
    /// string means no date selected — the underlying date picker
    /// will fall back to today's date for display purposes only.
    public var selectedDate: String
    /// Currently-selected time as HH:mm:ss. Used only by
    /// `calendarStyle == "clockAndCalendar"`; empty means midnight
    /// for persisted state and the platform default for display.
    public var selectedTime: String
    /// Visible month as ISO 8601 (yyyy-MM-01). Empty = follow
    /// `selectedDate`. Lets a user navigate the calendar without
    /// changing the selection.
    public var displayMonth: String
    /// Earliest date the user may pick, ISO 8601. Empty = no min.
    public var minDate: String
    /// Latest date the user may pick, ISO 8601. Empty = no max.
    public var maxDate: String
    /// Visual style: "graphical" (month grid, default), "textual"
    /// (compact text + stepper), "clockAndCalendar" (graphical
    /// month + analog clock).
    public var calendarStyle: String

    // Image-filter (CoreImage CIFilter applied to image parts only)
    /// Friendly filter name applied to the image at render time.
    /// Empty = no filter (the image renders as-is).
    /// Recognized: "" (none), "sepia", "blackwhite", "mono", "blur",
    /// "vignette", "invert", "posterize", "comic", "process",
    /// "transfer", "instant", "fade", "tonal", "noir", "chrome".
    /// Unknown values are treated as "" (no filter) — never crash.
    public var imageFilter: String
    /// 0…1 intensity for filters that take an `inputIntensity` /
    /// `inputAmount` / `inputRadius` parameter. Defaults to 0.7 so
    /// a freshly-applied filter looks meaningful without further
    /// tuning. Ignored by filters that don't accept an intensity.
    public var imageFilterIntensity: Double

    // PDF-specific
    /// File path or HTTP URL of the PDF to display. Empty when no
    /// document is loaded — the renderer shows a placeholder.
    public var pdfURL: String
    /// Optional reference to a stack-embedded PDF asset. When present,
    /// this wins over `pdfURL` and keeps exported stacks self-contained.
    public var pdfAssetRef: AssetRef?
    /// 1-based page index currently shown by `PDFView`.
    public var pdfCurrentPage: Int
    /// Display mode: "single" (one page at a time), "continuous"
    /// (vertical scroll through all pages, default), "twoUp" (two
    /// pages side-by-side).
    public var pdfDisplayMode: String
    /// When true, `PDFView` autoScales each page to fit the part's
    /// rect. Defaults to true.
    public var pdfAutoScales: Bool

    // Map-specific
    /// Latitude of the map center, decimal degrees.
    public var mapCenterLat: Double
    /// Longitude of the map center, decimal degrees.
    public var mapCenterLon: Double
    /// Zoom level expressed as a span in degrees (smaller = more
    /// zoomed in). Default 0.05 ≈ city blocks.
    public var mapSpan: Double
    /// "standard" (street map, default), "satellite", "hybrid"
    /// (satellite + street labels), "mutedStandard".
    public var mapType: String
    /// JSON-encoded `[{lat, lon, title}]` annotations to drop on
    /// the map. Empty string means no annotations.
    public var mapAnnotationsJSON: String
    /// Human-friendly location string the user enters (place name,
    /// street address, or US ZIP). When non-empty, MapHostNSView
    /// geocodes it via CLGeocoder and writes the resolved lat/lon
    /// back into the part so HypeTalk reads and save/load always
    /// see authoritative coordinates. Empty = use lat/lon directly.
    public var mapLocation: String
    /// When true, the live MapKit view shows the device's current-location
    /// blue dot (`MKMapView.showsUserLocation`). Default false — enabling it
    /// triggers a Core Location authorization prompt the first time the map
    /// is shown in browse mode. Author-controlled, persisted, HypeTalk-settable.
    public var mapShowsUserLocation: Bool

    // ColorWell-specific
    /// Currently-bound color as a hex string (e.g. "#FF5500").
    public var colorWellHex: String
    /// Whether the well exposes the "Show Colors" picker on click
    /// (default true) — false makes it a static color swatch.
    public var colorWellInteractive: Bool

    // Form-control-shared (stepper, slider, toggle, segmented)
    /// Numeric value: stepper / slider position, 0|1 for toggle, or
    /// the 0-based selected segment index for segmented control.
    public var controlValue: Double
    /// Minimum bound for stepper / slider. Ignored by toggle and
    /// segmented.
    public var controlMin: Double
    /// Maximum bound for stepper / slider.
    public var controlMax: Double
    /// Stepper increment (and slider tick spacing when applicable).
    public var controlStep: Double
    /// Pipe-separated labels for segmented control (e.g.
    /// "Day|Week|Month"). Only meaningful when partType == .segmented.
    public var segmentItems: String

    // AudioRecorder-specific
    /// True while the recorder is actively capturing. Setting this
    /// to true via the AI / HypeTalk surface starts a recording;
    /// setting to false stops it. The host runtime reflects engine
    /// state back into the document so HypeTalk reads stay accurate.
    public var audioRecording: Bool
    /// Absolute path the recorder writes to. Empty = use a temp
    /// file under `FileManager.temporaryDirectory` named after the
    /// part. The path is captured at start-of-recording time.
    public var audioOutputPath: String
    /// Output format. "m4a" (AAC, default) or "caf" (LinearPCM in
    /// CoreAudio Format). m4a is what most users want — small files
    /// + native macOS playback.
    public var audioFormat: String
    /// Last-known recording duration in seconds. Updated ~10x/sec
    /// while recording so HypeTalk reads of `the duration of
    /// recorder "X"` reflect live progress without polling AVKit
    /// directly.
    public var audioDuration: Double
    /// True while the recorder is actively playing back its
    /// recorded file. Setting this to true via the AI / HypeTalk
    /// surface starts playback of `audioOutputPath`; setting to
    /// false stops. Mutually exclusive with `audioRecording` —
    /// the host stops one before starting the other.
    public var audioPlaying: Bool
    /// When true, the most recent recording is copied into the stack
    /// document so the stack remains portable without the external
    /// output file.
    public var audioEmbedInStack: Bool
    /// Embedded bytes for the most recent recording. SQLite packages
    /// store this in the `parts.audio_data` BLOB column and restore it
    /// into the runtime model on load.
    public var audioData: Data?

    // Music-control-specific (AudioKit-backed at runtime, MusicKit by reference)
    /// Name of the stack music pattern this control manipulates.
    public var musicPatternName: String
    /// Default instrument name for keyboard / pattern creation controls.
    public var musicInstrumentName: String
    /// Integer tempo in beats per minute for controls that create or play patterns.
    /// Stored as Double for document-schema compatibility; all writes clamp to 1...320.
    public var musicTempo: Double
    /// Rendered piano keyboard size. Supported values are 49, 61, 76, and 88.
    /// Invalid persisted/scripted values normalize to the closest supported size.
    public var musicKeyCount: Int
    /// Whether a piano keyboard visibly labels itself as a piano keyboard.
    public var musicShowControlType: Bool
    /// Whether a piano keyboard visibly shows its bound pattern name.
    public var musicShowPattern: Bool
    /// Whether a piano keyboard visibly shows a runtime instrument picker.
    public var musicShowInstrument: Bool
    /// Whether a piano keyboard visibly shows its tempo.
    public var musicShowTempo: Bool
    /// Whether playback should loop when started from this control.
    public var musicLoop: Bool
    /// Normalized playback volume, 0...1.
    public var musicVolume: Double
    /// JSON or newline/pipe encoded control data for sequencer and mixer UIs.
    public var musicTrackData: String
    /// Source backing this music control: Hype pattern, Apple Music catalog,
    /// Apple Music library, playlist, or station. Stored as a string for
    /// forward-compatible document decoding.
    public var musicSourceKind: String
    /// Apple Music item ID or queue name. This is a reference only; audio bytes
    /// remain external licensed content.
    public var musicSourceID: String
    /// Apple Music item type such as song, album, playlist, or station.
    public var musicSourceType: String
    /// Metadata snapshots for offline display and diagnostics.
    public var musicSourceTitle: String
    public var musicSourceArtist: String
    public var musicSourceAlbum: String
    public var musicArtworkURL: String
    /// Last requested playback position in seconds for MusicKit-backed
    /// browser controls. This is declarative state only; live playback is
    /// owned by the MusicKit provider.
    public var musicPosition: Double
    /// Duration snapshot in seconds for the selected MusicKit item when
    /// MusicKit exposes it. Empty/unknown durations are stored as 0.
    public var musicDuration: Double
    /// Stored queue/search metadata for Apple Music browser and queue controls.
    public var musicQueueData: String
    public var musicSearchTerm: String
    public var musicSearchScope: String

    // ProgressView-specific
    /// Current progress value; 0..progressTotal. Default 0.
    public var progressValue: Double
    /// Maximum value for the progress bar. Must be > 0 to avoid
    /// divide-by-zero in the renderer. Clamped to max(value, 1e-10)
    /// at store time (security condition 5).
    public var progressTotal: Double
    /// When true the control renders as a circular NSProgressIndicator
    /// spinner; when false a linear bar is used. Default false.
    public var progressIsCircular: Bool
    /// When true the indicator animates continuously in an indeterminate
    /// (barber-pole / spinner) style, ignoring value/total. Default false.
    public var progressIsIndeterminate: Bool
    /// Optional caption shown above the bar. Default "". Capped at 256
    /// chars (security condition 6).
    public var progressLabel: String
    /// Optional tint color hex (e.g. "#FF8800"). Empty = system accent.
    public var progressTint: String
    /// Number of decimal places the value is rounded to when written
    /// (via HypeTalk setter or `set_part_property`). Default 0 →
    /// integral increments only, matching the documented gauge
    /// behaviour. Negative values are treated as 0; values above 10
    /// are capped (defensive). With `decimals = 0`, a script doing
    /// `set the value of me to the value of me + 0.1` snaps to
    /// integer boundaries.
    public var progressDecimals: Int

    // Gauge-specific
    /// Current gauge value within [gaugeMin, gaugeMax]. Default 0.
    public var gaugeValue: Double
    /// Range minimum. Default 0.
    public var gaugeMin: Double
    /// Range maximum. Default 1.0. Must be > gaugeMin; enforced at
    /// store time as max = min + 1 if max <= min (security condition 5).
    public var gaugeMax: Double
    /// Visual style: "linearCapacity" (default) | "accessoryCircular" |
    /// "accessoryCircularCapacity" | "accessoryLinear" | "accessoryLinearCapacity".
    public var gaugeStyle: String
    /// Optional tint color hex. Empty = system accent.
    public var gaugeTint: String
    /// Label shown near the gauge. Capped at 256 chars.
    public var gaugeLabel: String
    /// Label at the minimum end of the gauge.
    public var gaugeMinLabel: String
    /// Label at the maximum end of the gauge.
    public var gaugeMaxLabel: String
    /// Number of decimal places the gauge should round its value to.
    /// Default 0 → integral increments only. Applies both to the
    /// displayed value (in the SwiftUI Gauge's currentValueLabel /
    /// renderer text) and to the writeback when the user scrubs the
    /// gauge interactively. A value of 2 would round 3.14159 → 3.14.
    /// Negative values are treated as 0 (defensive).
    public var gaugeDecimals: Int

    // Menu-specific
    /// Newline-separated "Label||script" pairs defining the action items.
    /// Double-pipe separates label from optional inline HypeTalk. Capped
    /// at 64 KB (security condition 6).
    public var menuItems: String
    /// Text shown on the menu button face. Default "Menu". Capped at 256.
    public var menuTitle: String

    // SearchField-specific
    /// Currently bound search text. Capped at 1 KB (security condition 6).
    public var searchText: String
    /// Placeholder text shown when the field is empty. Default "Search".
    /// Capped at 256 chars.
    public var searchPrompt: String
    /// When true, the `searchChanged` message fires on every keystroke
    /// (debounced ~300ms). When false it fires only on Return. Default false.
    public var searchSendsImmediately: Bool

    // Divider-specific
    /// "horizontal" (default) or "vertical".
    public var dividerOrientation: String
    /// Line thickness in points. Default 1.0.
    public var dividerThickness: Double
    /// Line color hex (e.g. "#AAAAAA"). Empty = NSColor.separatorColor.
    public var dividerColor: String

    // Scene3D-specific (SceneKit)
    /// File path or http(s) URL of the 3D model to load. `.usdz`,
    /// `.scn`, `.dae`, and `.obj` (with materials) all supported by
    /// SCNScene's URL initializer.
    public var scene3DURL: String
    /// Lets the user orbit / pan / zoom the camera with mouse + scroll.
    public var scene3DAllowsCameraControl: Bool
    /// Adds an ambient + omni light if the loaded scene has none.
    public var scene3DAutoLighting: Bool
    /// Background color hex behind the 3D scene. Empty = let the
    /// scene's own background asset show through.
    public var scene3DBackground: String
    /// Anti-aliasing mode: "none" / "multisampling2X" /
    /// "multisampling4X" / "multisampling8X". Default "multisampling4X".
    public var scene3DAntialiasing: String
    /// The raw source path supplied by the author via `set the object of
    /// scene3d "X" to "/path/to/model.stl"` or the inspector "Choose..."
    /// button. For non-STL files this mirrors `scene3DURL`. For STL files
    /// the converter writes the cache-hit OBJ path into `scene3DURL` while
    /// this field retains the original `.stl` path so HypeTalk reads of
    /// `the object of scene3d "X"` return the author-visible path, not the
    /// internal cache path.
    public var scene3DSourceURL: String
    /// Optional reference to a `AssetRepository` asset of kind
    /// `.model3D`. When non-nil, `Scene3DHostNSView` resolves the
    /// asset's bytes through `AssetRepository.asset(byId:)`, writes
    /// them to a short-lived temp file under
    /// `URL.temporaryDirectory/hype-scene3d/<id>.<ext>`,
    /// and hands the URL to `Scene3DAssetLoader`. This is the
    /// preferred path for Meshy-generated and document-embedded
    /// models; `scene3DSourceURL` / `scene3DURL` remain as the
    /// legacy file-URL path. When BOTH are set, `scene3DAssetRef`
    /// wins.
    public var scene3DAssetRef: AssetRef?

    // Script
    public var script: String

    public init(
        id: UUID = UUID(),
        partType: PartType,
        cardId: UUID? = nil,
        backgroundId: UUID? = nil,
        name: String = "",
        sortKey: String = "a0",
        left: Double = 100,
        top: Double = 100,
        width: Double = 120,
        height: Double = 40
    ) {
        self.id = id
        self.partType = partType
        self.cardId = cardId
        self.backgroundId = backgroundId
        self.name = name
        self.sortKey = sortKey
        self.groupId = nil
        self.left = left
        self.top = top
        self.width = width
        self.height = height
        self.rotation = 0
        self.visible = true
        self.enabled = true
        self.hilite = false
        self.autoHilite = true
        self.textContent = ""
        self.textFont = "Apple Braille"
        self.textSize = 14
        self.textStyle = "plain"
        self.textAlign = (partType == .field) ? .left : .center
        self.fontColor = ""   // "auto" — renderers compute from contrast
        self.helpText = ""    // no hover help bubble unless author opts in
        self.buttonStyle = .default
        self.showName = true
        self.iconId = nil
        self.family = 0
        self.popupItems = ""
        self.fieldStyle = .rectangle
        self.lockText = false
        self.dontWrap = false
        self.wideMargins = false
        self.richText = false
        self.enterKeyEnabled = false
        self.htmlContent = ""
        self.shapeType = .rectangle
        self.fillColor = "#FFFFFF"
        self.strokeColor = "#000000"
        self.strokeWidth = 1
        self.cornerRadius = 8
        self.pathData = []
        self.url = partType == .webpage ? "http://" : ""
        self.urlSourceFieldId = nil
        self.videoURL = ""
        self.videoCurrentTime = 0
        self.videoDuration = 0
        self.videoPlayRate = 1
        self.videoAssetRef = nil
        self.videoAutoplay = false
        self.videoLoop = false
        self.videoVolume = 1
        self.chartData = ""
        self.imageData = nil
        self.invertOnClick = false
        self.animated = true
        self.transparentBackground = false
        self.sceneSpec = ""
        self.selectedDate = ""
        self.selectedTime = ""
        self.displayMonth = ""
        self.minDate = ""
        self.maxDate = ""
        self.calendarStyle = "graphical"
        self.imageFilter = ""
        self.imageFilterIntensity = 0.7
        self.pdfURL = ""
        self.pdfAssetRef = nil
        self.pdfCurrentPage = 1
        self.pdfDisplayMode = "continuous"
        self.pdfAutoScales = true
        self.mapCenterLat = 37.7749
        self.mapCenterLon = -122.4194
        self.mapSpan = 0.05
        self.mapType = "standard"
        self.mapAnnotationsJSON = ""
        self.mapLocation = ""
        self.mapShowsUserLocation = false
        self.colorWellHex = "#FF5500"
        self.colorWellInteractive = true
        self.controlValue = 0
        self.controlMin = 0
        self.controlMax = 100
        self.controlStep = 1
        self.segmentItems = "First|Second|Third"
        self.audioRecording = false
        self.audioOutputPath = ""
        self.audioFormat = "m4a"
        self.audioDuration = 0
        self.audioPlaying = false
        self.audioEmbedInStack = false
        self.audioData = nil
        self.musicPatternName = ""
        self.musicInstrumentName = "Acoustic Grand Piano"
        self.musicTempo = Double(MusicTempo.defaultBPM)
        self.musicKeyCount = MusicKeyboardKeyCount.defaultValue
        self.musicShowControlType = false
        self.musicShowPattern = false
        self.musicShowInstrument = false
        self.musicShowTempo = false
        self.musicLoop = false
        self.musicVolume = 1
        self.musicTrackData = ""
        self.musicSourceKind = MusicSourceKind.hypePattern.rawValue
        self.musicSourceID = ""
        self.musicSourceType = AppleMusicItemKind.song.rawValue
        self.musicSourceTitle = ""
        self.musicSourceArtist = ""
        self.musicSourceAlbum = ""
        self.musicArtworkURL = ""
        self.musicPosition = 0
        self.musicDuration = 0
        self.musicQueueData = ""
        self.musicSearchTerm = ""
        self.musicSearchScope = AppleMusicSearchScope.catalog.rawValue
        if partType == .appleMusicBrowser {
            self.musicSourceKind = MusicSourceKind.appleMusicCatalog.rawValue
            self.musicInstrumentName = ""
        }
        self.progressValue = 0
        self.progressTotal = 1.0
        self.progressIsCircular = false
        self.progressIsIndeterminate = false
        self.progressLabel = ""
        self.progressTint = ""
        self.progressDecimals = 0
        self.gaugeValue = 0
        self.gaugeMin = 0
        self.gaugeMax = 1.0
        self.gaugeStyle = "linearCapacity"
        self.gaugeTint = ""
        self.gaugeLabel = ""
        self.gaugeMinLabel = ""
        self.gaugeMaxLabel = ""
        self.gaugeDecimals = 0
        self.menuItems = ""
        self.menuTitle = "Menu"
        self.searchText = ""
        self.searchPrompt = "Search"
        self.searchSendsImmediately = false
        self.dividerOrientation = "horizontal"
        self.dividerThickness = 1.0
        self.dividerColor = ""
        self.scene3DURL = ""
        self.scene3DAllowsCameraControl = true
        self.scene3DAutoLighting = true
        self.scene3DBackground = ""
        self.scene3DAntialiasing = "multisampling4X"
        self.scene3DSourceURL = ""
        self.scene3DAssetRef = nil
        self.script = ""
    }

    // Custom decoder for backward compatibility with documents lacking enterKeyEnabled.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        partType = try container.decode(PartType.self, forKey: .partType)
        cardId = try container.decodeIfPresent(UUID.self, forKey: .cardId)
        backgroundId = try container.decodeIfPresent(UUID.self, forKey: .backgroundId)
        name = try container.decode(String.self, forKey: .name)
        sortKey = try container.decode(String.self, forKey: .sortKey)
        // Grouping was added after the initial Part schema. Missing
        // values mean "not grouped" for older .hype documents.
        groupId = try container.decodeIfPresent(UUID.self, forKey: .groupId)
        left = try container.decode(Double.self, forKey: .left)
        top = try container.decode(Double.self, forKey: .top)
        width = try container.decode(Double.self, forKey: .width)
        height = try container.decode(Double.self, forKey: .height)
        // `rotation` was added after the initial Part schema —
        // accept missing values and default to 0 so older .hype
        // files still load.
        rotation = try container.decodeIfPresent(Double.self, forKey: .rotation) ?? 0
        visible = try container.decode(Bool.self, forKey: .visible)
        enabled = try container.decode(Bool.self, forKey: .enabled)
        hilite = try container.decode(Bool.self, forKey: .hilite)
        autoHilite = try container.decode(Bool.self, forKey: .autoHilite)
        textContent = try container.decode(String.self, forKey: .textContent)
        textFont = try container.decode(String.self, forKey: .textFont)
        textSize = try container.decode(Double.self, forKey: .textSize)
        textStyle = try container.decode(String.self, forKey: .textStyle)
        // Added after the initial schema; `decodeIfPresent ?? ""`
        // keeps older `.hype` documents loading unchanged. The empty
        // string is the "auto / contrast-aware" sentinel.
        fontColor = try container.decodeIfPresent(String.self, forKey: .fontColor) ?? ""
        helpText = try container.decodeIfPresent(String.self, forKey: .helpText) ?? ""
        textAlign = try container.decode(TextAlignment.self, forKey: .textAlign)
        buttonStyle = try container.decode(ButtonStyle.self, forKey: .buttonStyle)
        showName = try container.decode(Bool.self, forKey: .showName)
        iconId = try container.decodeIfPresent(UUID.self, forKey: .iconId)
        family = try container.decode(Int.self, forKey: .family)
        popupItems = try container.decodeIfPresent(String.self, forKey: .popupItems) ?? ""
        fieldStyle = try container.decode(FieldStyle.self, forKey: .fieldStyle)
        lockText = try container.decode(Bool.self, forKey: .lockText)
        dontWrap = try container.decode(Bool.self, forKey: .dontWrap)
        wideMargins = try container.decode(Bool.self, forKey: .wideMargins)
        richText = try container.decode(Bool.self, forKey: .richText)
        enterKeyEnabled = try container.decodeIfPresent(Bool.self, forKey: .enterKeyEnabled) ?? false
        htmlContent = try container.decode(String.self, forKey: .htmlContent)
        shapeType = try container.decode(ShapeType.self, forKey: .shapeType)
        fillColor = try container.decode(String.self, forKey: .fillColor)
        strokeColor = try container.decode(String.self, forKey: .strokeColor)
        strokeWidth = try container.decode(Double.self, forKey: .strokeWidth)
        cornerRadius = try container.decode(Double.self, forKey: .cornerRadius)
        pathData = try container.decode([PathPoint].self, forKey: .pathData)
        url = try container.decode(String.self, forKey: .url)
        urlSourceFieldId = try container.decodeIfPresent(UUID.self, forKey: .urlSourceFieldId)
        videoURL = try container.decodeIfPresent(String.self, forKey: .videoURL) ?? ""
        videoCurrentTime = try container.decodeIfPresent(Double.self, forKey: .videoCurrentTime) ?? 0
        videoDuration = try container.decodeIfPresent(Double.self, forKey: .videoDuration) ?? 0
        videoPlayRate = try container.decodeIfPresent(Double.self, forKey: .videoPlayRate) ?? 1
        videoAssetRef = try container.decodeIfPresent(AssetRef.self, forKey: .videoAssetRef)
        videoAutoplay = try container.decodeIfPresent(Bool.self, forKey: .videoAutoplay) ?? false
        videoLoop = try container.decodeIfPresent(Bool.self, forKey: .videoLoop) ?? false
        videoVolume = try container.decodeIfPresent(Double.self, forKey: .videoVolume) ?? 1
        chartData = try container.decodeIfPresent(String.self, forKey: .chartData) ?? ""
        imageData = try container.decodeIfPresent(Data.self, forKey: .imageData)
        invertOnClick = try container.decodeIfPresent(Bool.self, forKey: .invertOnClick) ?? false
        // `animated` was added after the initial Part schema —
        // accept missing values and default to true so older .hype
        // files still load and GIFs animate automatically.
        animated = try container.decodeIfPresent(Bool.self, forKey: .animated) ?? true
        // Backward-compatible: pre-transparent-background documents
        // default this flag to false so existing images render the
        // same way they did before the feature shipped.
        transparentBackground = try container.decodeIfPresent(Bool.self, forKey: .transparentBackground) ?? false
        sceneSpec = try container.decodeIfPresent(String.self, forKey: .sceneSpec) ?? ""
        // Calendar fields — added later, all backward-compat optional.
        selectedDate = try container.decodeIfPresent(String.self, forKey: .selectedDate) ?? ""
        selectedTime = try container.decodeIfPresent(String.self, forKey: .selectedTime) ?? ""
        displayMonth = try container.decodeIfPresent(String.self, forKey: .displayMonth) ?? ""
        minDate = try container.decodeIfPresent(String.self, forKey: .minDate) ?? ""
        maxDate = try container.decodeIfPresent(String.self, forKey: .maxDate) ?? ""
        calendarStyle = try container.decodeIfPresent(String.self, forKey: .calendarStyle) ?? "graphical"
        // Image filter — backward-compat optional.
        imageFilter = try container.decodeIfPresent(String.self, forKey: .imageFilter) ?? ""
        imageFilterIntensity = try container.decodeIfPresent(Double.self, forKey: .imageFilterIntensity) ?? 0.7
        // PDF fields — backward-compat optional.
        pdfURL = try container.decodeIfPresent(String.self, forKey: .pdfURL) ?? ""
        pdfAssetRef = try container.decodeIfPresent(AssetRef.self, forKey: .pdfAssetRef)
        pdfCurrentPage = try container.decodeIfPresent(Int.self, forKey: .pdfCurrentPage) ?? 1
        pdfDisplayMode = try container.decodeIfPresent(String.self, forKey: .pdfDisplayMode) ?? "continuous"
        pdfAutoScales = try container.decodeIfPresent(Bool.self, forKey: .pdfAutoScales) ?? true
        // Map fields — backward-compat optional.
        mapCenterLat = try container.decodeIfPresent(Double.self, forKey: .mapCenterLat) ?? 37.7749
        mapCenterLon = try container.decodeIfPresent(Double.self, forKey: .mapCenterLon) ?? -122.4194
        mapSpan = try container.decodeIfPresent(Double.self, forKey: .mapSpan) ?? 0.05
        mapType = try container.decodeIfPresent(String.self, forKey: .mapType) ?? "standard"
        mapAnnotationsJSON = try container.decodeIfPresent(String.self, forKey: .mapAnnotationsJSON) ?? ""
        // mapLocation — added after the initial map schema; backward-compat optional.
        mapLocation = try container.decodeIfPresent(String.self, forKey: .mapLocation) ?? ""
        // mapShowsUserLocation — added with "user location" feature; backward-compat optional.
        mapShowsUserLocation = try container.decodeIfPresent(Bool.self, forKey: .mapShowsUserLocation) ?? false
        // ColorWell fields — backward-compat optional.
        colorWellHex = try container.decodeIfPresent(String.self, forKey: .colorWellHex) ?? "#FF5500"
        colorWellInteractive = try container.decodeIfPresent(Bool.self, forKey: .colorWellInteractive) ?? true
        // Form-control fields — backward-compat optional.
        controlValue = try container.decodeIfPresent(Double.self, forKey: .controlValue) ?? 0
        controlMin = try container.decodeIfPresent(Double.self, forKey: .controlMin) ?? 0
        controlMax = try container.decodeIfPresent(Double.self, forKey: .controlMax) ?? 100
        controlStep = try container.decodeIfPresent(Double.self, forKey: .controlStep) ?? 1
        segmentItems = try container.decodeIfPresent(String.self, forKey: .segmentItems) ?? "First|Second|Third"
        // AudioRecorder fields — backward-compat optional.
        audioRecording = try container.decodeIfPresent(Bool.self, forKey: .audioRecording) ?? false
        audioOutputPath = try container.decodeIfPresent(String.self, forKey: .audioOutputPath) ?? ""
        audioFormat = try container.decodeIfPresent(String.self, forKey: .audioFormat) ?? "m4a"
        audioDuration = try container.decodeIfPresent(Double.self, forKey: .audioDuration) ?? 0
        audioPlaying = try container.decodeIfPresent(Bool.self, forKey: .audioPlaying) ?? false
        audioEmbedInStack = try container.decodeIfPresent(Bool.self, forKey: .audioEmbedInStack) ?? false
        audioData = try container.decodeIfPresent(Data.self, forKey: .audioData)
        // Music-control fields — backward-compat optional.
        musicPatternName = try container.decodeIfPresent(String.self, forKey: .musicPatternName) ?? ""
        musicInstrumentName = try container.decodeIfPresent(String.self, forKey: .musicInstrumentName) ?? "Acoustic Grand Piano"
        musicTempo = Double(MusicTempo.clamp(try container.decodeIfPresent(Double.self, forKey: .musicTempo) ?? Double(MusicTempo.defaultBPM)))
        musicKeyCount = MusicKeyboardKeyCount.normalize(try container.decodeIfPresent(Int.self, forKey: .musicKeyCount) ?? MusicKeyboardKeyCount.defaultValue)
        musicShowControlType = try container.decodeIfPresent(Bool.self, forKey: .musicShowControlType) ?? false
        musicShowPattern = try container.decodeIfPresent(Bool.self, forKey: .musicShowPattern) ?? false
        musicShowInstrument = try container.decodeIfPresent(Bool.self, forKey: .musicShowInstrument) ?? false
        musicShowTempo = try container.decodeIfPresent(Bool.self, forKey: .musicShowTempo) ?? false
        musicLoop = try container.decodeIfPresent(Bool.self, forKey: .musicLoop) ?? false
        musicVolume = try container.decodeIfPresent(Double.self, forKey: .musicVolume) ?? 1
        musicTrackData = try container.decodeIfPresent(String.self, forKey: .musicTrackData) ?? ""
        musicSourceKind = try container.decodeIfPresent(String.self, forKey: .musicSourceKind) ?? MusicSourceKind.hypePattern.rawValue
        musicSourceID = try container.decodeIfPresent(String.self, forKey: .musicSourceID) ?? ""
        musicSourceType = try container.decodeIfPresent(String.self, forKey: .musicSourceType) ?? AppleMusicItemKind.song.rawValue
        musicSourceTitle = try container.decodeIfPresent(String.self, forKey: .musicSourceTitle) ?? ""
        musicSourceArtist = try container.decodeIfPresent(String.self, forKey: .musicSourceArtist) ?? ""
        musicSourceAlbum = try container.decodeIfPresent(String.self, forKey: .musicSourceAlbum) ?? ""
        musicArtworkURL = try container.decodeIfPresent(String.self, forKey: .musicArtworkURL) ?? ""
        musicPosition = try container.decodeIfPresent(Double.self, forKey: .musicPosition) ?? 0
        musicDuration = try container.decodeIfPresent(Double.self, forKey: .musicDuration) ?? 0
        musicQueueData = try container.decodeIfPresent(String.self, forKey: .musicQueueData) ?? ""
        musicSearchTerm = try container.decodeIfPresent(String.self, forKey: .musicSearchTerm) ?? ""
        musicSearchScope = try container.decodeIfPresent(String.self, forKey: .musicSearchScope) ?? AppleMusicSearchScope.catalog.rawValue
        // Scene3D fields — backward-compat optional.
        scene3DURL = try container.decodeIfPresent(String.self, forKey: .scene3DURL) ?? ""
        scene3DAllowsCameraControl = try container.decodeIfPresent(Bool.self, forKey: .scene3DAllowsCameraControl) ?? true
        scene3DAutoLighting = try container.decodeIfPresent(Bool.self, forKey: .scene3DAutoLighting) ?? true
        scene3DBackground = try container.decodeIfPresent(String.self, forKey: .scene3DBackground) ?? ""
        scene3DAntialiasing = try container.decodeIfPresent(String.self, forKey: .scene3DAntialiasing) ?? "multisampling4X"
        // scene3DSourceURL — added with STL import; backward-compat optional.
        scene3DSourceURL = try container.decodeIfPresent(String.self, forKey: .scene3DSourceURL) ?? ""
        // scene3DAssetRef — added with Meshy Phase 1; backward-compat optional.
        // When absent (pre-Meshy documents), defaults to nil and the host view
        // falls back to the scene3DURL path.
        scene3DAssetRef = try container.decodeIfPresent(AssetRef.self, forKey: .scene3DAssetRef)
        // ProgressView fields — backward-compat optional.
        progressValue = try container.decodeIfPresent(Double.self, forKey: .progressValue) ?? 0
        progressTotal = try container.decodeIfPresent(Double.self, forKey: .progressTotal) ?? 1.0
        progressIsCircular = try container.decodeIfPresent(Bool.self, forKey: .progressIsCircular) ?? false
        progressIsIndeterminate = try container.decodeIfPresent(Bool.self, forKey: .progressIsIndeterminate) ?? false
        progressLabel = try container.decodeIfPresent(String.self, forKey: .progressLabel) ?? ""
        progressTint = try container.decodeIfPresent(String.self, forKey: .progressTint) ?? ""
        progressDecimals = try container.decodeIfPresent(Int.self, forKey: .progressDecimals) ?? 0
        // Gauge fields — backward-compat optional.
        gaugeValue = try container.decodeIfPresent(Double.self, forKey: .gaugeValue) ?? 0
        gaugeMin = try container.decodeIfPresent(Double.self, forKey: .gaugeMin) ?? 0
        gaugeMax = try container.decodeIfPresent(Double.self, forKey: .gaugeMax) ?? 1.0
        gaugeStyle = try container.decodeIfPresent(String.self, forKey: .gaugeStyle) ?? "linearCapacity"
        gaugeTint = try container.decodeIfPresent(String.self, forKey: .gaugeTint) ?? ""
        gaugeLabel = try container.decodeIfPresent(String.self, forKey: .gaugeLabel) ?? ""
        gaugeMinLabel = try container.decodeIfPresent(String.self, forKey: .gaugeMinLabel) ?? ""
        gaugeMaxLabel = try container.decodeIfPresent(String.self, forKey: .gaugeMaxLabel) ?? ""
        gaugeDecimals = try container.decodeIfPresent(Int.self, forKey: .gaugeDecimals) ?? 0
        // Menu fields — backward-compat optional.
        menuItems = try container.decodeIfPresent(String.self, forKey: .menuItems) ?? ""
        menuTitle = try container.decodeIfPresent(String.self, forKey: .menuTitle) ?? "Menu"
        // SearchField fields — backward-compat optional.
        searchText = try container.decodeIfPresent(String.self, forKey: .searchText) ?? ""
        searchPrompt = try container.decodeIfPresent(String.self, forKey: .searchPrompt) ?? "Search"
        searchSendsImmediately = try container.decodeIfPresent(Bool.self, forKey: .searchSendsImmediately) ?? false
        // Divider fields — backward-compat optional.
        dividerOrientation = try container.decodeIfPresent(String.self, forKey: .dividerOrientation) ?? "horizontal"
        dividerThickness = try container.decodeIfPresent(Double.self, forKey: .dividerThickness) ?? 1.0
        dividerColor = try container.decodeIfPresent(String.self, forKey: .dividerColor) ?? ""
        script = try container.decode(String.self, forKey: .script)

        // ----- Legacy-PartType migration -----
        //
        // The standalone `toggle`, `menu`, `link`, and `searchField`
        // PartTypes were collapsed into ButtonStyle.toggle /
        // ButtonStyle.popup / ButtonStyle.link / FieldStyle.search
        // to give the user one consistent interactive-button surface
        // and one text-input surface. Old documents that still have
        // these PartTypes get rewritten in-place at decode time so
        // every downstream consumer (renderer, host view, AI tool,
        // HypeTalk getter) only ever sees the canonical button/field
        // shapes. The `unknown` filter in `HypeDocument.init(from:)`
        // does NOT see these — they migrate to a real PartType.
        switch partType {
        case .toggle:
            partType = .button
            buttonStyle = .toggle
            // controlValue 0/1 → hilite Bool. Migration is one-way;
            // saving back will store as a button.
            hilite = controlValue >= 0.5
        case .menu:
            partType = .button
            buttonStyle = .popup
            // menuItems format is `Label||script\nLabel||script`.
            // popupItems is just `Label\n` lines. We strip the `||`
            // suffix per item — per-item scripts don't survive the
            // migration. The button's existing `script` is preserved
            // so authors can use a generic `on mouseUp` that reads
            // the selected `textContent`.
            popupItems = menuItems
                .split(separator: "\n", omittingEmptySubsequences: true)
                .map { String($0).split(separator: "|", omittingEmptySubsequences: false).first.map(String.init) ?? "" }
                .joined(separator: "\n")
        case .link:
            partType = .button
            buttonStyle = .link
            // `url` and `textContent` are already on Part — link's
            // text was stored in textContent. No mapping needed.
        case .searchField:
            partType = .field
            fieldStyle = .search
            // `searchText` becomes the field's textContent. The
            // search-specific lifecycle messages (searchChanged,
            // searchSubmitted) still dispatch from FieldHostNSView
            // when fieldStyle == .search.
            if !searchText.isEmpty && textContent.isEmpty {
                textContent = searchText
            }
        default:
            break
        }
    }
}

// MARK: - Numeric form-control value normalization
//
// Single source of truth for how `gaugeValue` and `progressValue`
// are clamped and rounded when written. The architect audit found
// THREE different behaviors for these properties across the
// HypeTalk interpreter, the AI tool dispatcher, and the
// `set_part_property property=value` overload — same input
// produced different stored output depending on which path you
// took. Routing every setter through these helpers fixes the
// drift and keeps the rounding rule (multiply by 10^decimals,
// round to nearest, divide back) in one place.
public extension Part {
    /// Apply a new gauge value, clamping to `[gaugeMin, gaugeMax]`.
    /// When `gaugeDecimals > 0`, additionally round to that many
    /// decimal places. The default `gaugeDecimals == 0` preserves
    /// full Double precision — that's the historical behavior of
    /// HypeTalk's `set the gaugeValue of …` and the AI tool's
    /// `set_part_property property=gaugevalue`, and it's what most
    /// users expect when they pass a fractional value without
    /// opting into integer-only steps. Setting `gaugeDecimals = 1`
    /// (or higher) is the explicit opt-in to quantized behavior.
    mutating func setGaugeValue(_ raw: Double) {
        let clamped = min(gaugeMax, max(gaugeMin, raw))
        let d = max(0, gaugeDecimals)
        if d == 0 {
            gaugeValue = clamped
        } else {
            let scale = pow(10.0, Double(d))
            gaugeValue = (clamped * scale).rounded() / scale
        }
    }

    /// Apply a new progress value, clamping to `[0, progressTotal]`
    /// and rounding to the part's `progressDecimals` precision.
    /// progressView's contract differs from the gauge: `decimals=0`
    /// means **integer-only steps** (verified by
    /// `ProgressViewTests.defaultDecimalsRoundsToInteger`). Raise
    /// decimals to allow fractional precision.
    mutating func setProgressValue(_ raw: Double) {
        let total = max(1e-10, progressTotal)
        let clamped = min(total, max(0, raw))
        let d = max(0, progressDecimals)
        let scale = pow(10.0, Double(d))
        progressValue = (clamped * scale).rounded() / scale
    }
}
extension Part: Equatable {}
