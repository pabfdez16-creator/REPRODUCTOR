import UIKit
import AVFoundation

// App básica: abre un audio, lo reproduce y permite cambiar
// pitch, tempo, reverb (preset + dry/wet) y ecualizador de 3 bandas.
// Solo UIKit (SwiftUI no existe en iOS 12).

final class ViewController: UIViewController {

    // MARK: - Motor de audio

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private let eq = AVAudioUnitEQ(numberOfBands: 3)
    private let reverb = AVAudioUnitReverb()

    private var audioFile: AVAudioFile?
    private var isScheduled = false
    private var scheduleToken = 0

    private let presets: [(name: String, preset: AVAudioUnitReverbPreset)] = [
        ("Habitación pequeña", .smallRoom),
        ("Habitación mediana", .mediumRoom),
        ("Habitación grande", .largeRoom),
        ("Sala mediana", .mediumHall),
        ("Sala grande", .largeHall),
        ("Plate", .plate),
        ("Cámara grande", .largeChamber),
        ("Catedral", .cathedral)
    ]

    // MARK: - Interfaz

    private let fileLabel = UILabel()
    private let playButton = UIButton(type: .system)
    private let pitchSlider = UISlider()
    private let pitchValue = UILabel()
    private let tempoSlider = UISlider()
    private let tempoValue = UILabel()
    private let presetPicker = UIPickerView()
    private let mixSlider = UISlider()
    private let mixValue = UILabel()
    private let lowSlider = UISlider()
    private let lowValue = UILabel()
    private let midSlider = UISlider()
    private let midValue = UILabel()
    private let highSlider = UISlider()
    private let highValue = UILabel()

    // MARK: - Ciclo de vida

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        setupAudio()
        setupUI()
        applyAll()
    }

    // MARK: - Configuración del audio

    private func setupAudio() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            showMessage("No se pudo activar el audio: \(error.localizedDescription)")
        }

        engine.attach(player)
        engine.attach(timePitch)
        engine.attach(eq)
        engine.attach(reverb)

        // Ecualizador: graves (shelf), medios (campana) y agudos (shelf)
        let low = eq.bands[0]
        low.filterType = .lowShelf
        low.frequency = 100
        low.gain = 0
        low.bypass = false

        let mid = eq.bands[1]
        mid.filterType = .parametric
        mid.frequency = 1000
        mid.bandwidth = 1.0
        mid.gain = 0
        mid.bypass = false

        let high = eq.bands[2]
        high.filterType = .highShelf
        high.frequency = 8000
        high.gain = 0
        high.bypass = false

        reverb.loadFactoryPreset(presets[3].preset)
        reverb.wetDryMix = 0
    }

    // MARK: - Interfaz

    private func setupUI() {
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scroll.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scroll.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.trailingAnchor, constant: -16),
            stack.widthAnchor.constraint(equalTo: scroll.widthAnchor, constant: -32)
        ])

        // Archivo y reproducción
        fileLabel.text = "Ninguna canción cargada"
        fileLabel.numberOfLines = 2
        fileLabel.textAlignment = .center

        let openButton = UIButton(type: .system)
        openButton.setTitle("Abrir canción…", for: .normal)
        openButton.addTarget(self, action: #selector(openTapped), for: .touchUpInside)

        playButton.setTitle("Reproducir", for: .normal)
        playButton.titleLabel?.font = .systemFont(ofSize: 20, weight: .semibold)
        playButton.addTarget(self, action: #selector(playTapped), for: .touchUpInside)
        playButton.heightAnchor.constraint(equalToConstant: 44).isActive = true

        // Sliders
        configure(pitchSlider, min: -12, max: 12, value: 0)
        configure(tempoSlider, min: 0.5, max: 2.0, value: 1.0)
        configure(mixSlider, min: 0, max: 100, value: 0)
        configure(lowSlider, min: -12, max: 12, value: 0)
        configure(midSlider, min: -12, max: 12, value: 0)
        configure(highSlider, min: -12, max: 12, value: 0)

        // Selector de preset de reverb
        presetPicker.dataSource = self
        presetPicker.delegate = self
        presetPicker.selectRow(3, inComponent: 0, animated: false)
        presetPicker.heightAnchor.constraint(equalToConstant: 120).isActive = true

        let resetButton = UIButton(type: .system)
        resetButton.setTitle("Restablecer efectos", for: .normal)
        resetButton.addTarget(self, action: #selector(resetTapped), for: .touchUpInside)

        stack.addArrangedSubview(fileLabel)
        stack.addArrangedSubview(openButton)
        stack.addArrangedSubview(playButton)
        stack.addArrangedSubview(row("Pitch (semitonos)", pitchSlider, pitchValue))
        stack.addArrangedSubview(row("Tempo", tempoSlider, tempoValue))
        stack.addArrangedSubview(sectionLabel("Reverb"))
        stack.addArrangedSubview(presetPicker)
        stack.addArrangedSubview(row("Dry / Wet", mixSlider, mixValue))
        stack.addArrangedSubview(sectionLabel("Ecualizador"))
        stack.addArrangedSubview(row("Graves (100 Hz)", lowSlider, lowValue))
        stack.addArrangedSubview(row("Medios (1 kHz)", midSlider, midValue))
        stack.addArrangedSubview(row("Agudos (8 kHz)", highSlider, highValue))
        stack.addArrangedSubview(resetButton)
    }

    private func configure(_ slider: UISlider, min: Float, max: Float, value: Float) {
        slider.minimumValue = min
        slider.maximumValue = max
        slider.value = value
        slider.addTarget(self, action: #selector(sliderChanged), for: .valueChanged)
    }

    private func row(_ title: String, _ slider: UISlider, _ value: UILabel) -> UIView {
        let name = UILabel()
        name.text = title
        name.font = .systemFont(ofSize: 15, weight: .semibold)
        value.font = .monospacedDigitSystemFont(ofSize: 15, weight: .regular)
        value.textAlignment = .right
        value.setContentHuggingPriority(.required, for: .horizontal)

        let top = UIStackView(arrangedSubviews: [name, value])
        top.axis = .horizontal

        let container = UIStackView(arrangedSubviews: [top, slider])
        container.axis = .vertical
        container.spacing = 4
        return container
    }

    private func sectionLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: 20, weight: .bold)
        return label
    }

    // MARK: - Aplicar valores

    @objc private func sliderChanged() {
        applyAll()
    }

    private func applyAll() {
        let semitones = pitchSlider.value
        timePitch.pitch = semitones * 100          // el pitch va en cents
        pitchValue.text = String(format: "%+.2f", semitones)

        timePitch.rate = tempoSlider.value
        tempoValue.text = String(format: "%.0f %%", tempoSlider.value * 100)

        reverb.wetDryMix = mixSlider.value         // 0 = seco, 100 = solo reverb
        mixValue.text = String(format: "%.0f %%", mixSlider.value)

        eq.bands[0].gain = lowSlider.value
        eq.bands[1].gain = midSlider.value
        eq.bands[2].gain = highSlider.value
        lowValue.text = String(format: "%+.1f dB", lowSlider.value)
        midValue.text = String(format: "%+.1f dB", midSlider.value)
        highValue.text = String(format: "%+.1f dB", highSlider.value)
    }

    @objc private func resetTapped() {
        pitchSlider.value = 0
        tempoSlider.value = 1
        mixSlider.value = 0
        lowSlider.value = 0
        midSlider.value = 0
        highSlider.value = 0
        applyAll()
    }

    // MARK: - Abrir canción

    @objc private func openTapped() {
        let picker = UIDocumentPickerViewController(documentTypes: ["public.audio"], in: .import)
        picker.delegate = self
        present(picker, animated: true)
    }

    private func load(_ url: URL) {
        do {
            let file = try AVAudioFile(forReading: url)

            scheduleToken += 1
            if engine.isRunning { player.stop() }
            engine.stop()
            isScheduled = false
            audioFile = file

            let format = file.processingFormat
            engine.connect(player, to: timePitch, format: format)
            engine.connect(timePitch, to: eq, format: format)
            engine.connect(eq, to: reverb, format: format)
            engine.connect(reverb, to: engine.mainMixerNode, format: format)
            engine.prepare()
            try engine.start()

            fileLabel.text = url.lastPathComponent
            updatePlayButton()
        } catch {
            showMessage("No se pudo abrir el archivo: \(error.localizedDescription)")
        }
    }

    // MARK: - Reproducción

    @objc private func playTapped() {
        guard let file = audioFile else {
            showMessage("Primero abre una canción.")
            return
        }
        if player.isPlaying {
            player.pause()
        } else {
            do {
                if !engine.isRunning { try engine.start() }
                if !isScheduled { schedule(file) }
                player.play()
            } catch {
                showMessage("No se pudo reproducir: \(error.localizedDescription)")
            }
        }
        updatePlayButton()
    }

    private func schedule(_ file: AVAudioFile) {
        scheduleToken += 1
        let token = scheduleToken
        isScheduled = true
        // .dataPlayedBack avisa cuando el sonido ya ha terminado de oírse
        player.scheduleFile(file, at: nil, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self = self, token == self.scheduleToken else { return }
                self.isScheduled = false
                self.player.stop()
                self.updatePlayButton()
            }
        }
    }

    private func updatePlayButton() {
        playButton.setTitle(player.isPlaying ? "Pausa" : "Reproducir", for: .normal)
    }

    private func showMessage(_ text: String) {
        let alert = UIAlertController(title: nil, message: text, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

// MARK: - Selector de archivos

extension ViewController: UIDocumentPickerDelegate {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        load(url)
    }
}

// MARK: - Selector de presets de reverb

extension ViewController: UIPickerViewDataSource, UIPickerViewDelegate {
    func numberOfComponents(in pickerView: UIPickerView) -> Int { 1 }

    func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int {
        presets.count
    }

    func pickerView(_ pickerView: UIPickerView, titleForRow row: Int, forComponent component: Int) -> String? {
        presets[row].name
    }

    func pickerView(_ pickerView: UIPickerView, didSelectRow row: Int, inComponent component: Int) {
        reverb.loadFactoryPreset(presets[row].preset)
        reverb.wetDryMix = mixSlider.value   // por si al cambiar de preset se reinicia
    }
}
