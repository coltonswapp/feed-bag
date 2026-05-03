//
//  BathLogViewController.swift
//  feed-bag
//

import UIKit

final class BathLogViewController: UIViewController {
    private let datePicker: UIDatePicker = {
        let p = UIDatePicker()
        p.translatesAutoresizingMaskIntoConstraints = false
        p.datePickerMode = .dateAndTime
        p.maximumDate = Date()
        if #available(iOS 17.0, *) {
            p.preferredDatePickerStyle = .inline
        } else {
            p.preferredDatePickerStyle = .compact
        }
        return p
    }()

    private let notesField: UITextField = {
        let t = UITextField()
        t.translatesAutoresizingMaskIntoConstraints = false
        t.placeholder = "Notes (optional)"
        t.borderStyle = .roundedRect
        t.font = .bodyM
        return t
    }()

    private let saveButton = NNPrimaryButton(title: "Save")

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appAccentDidChange),
            name: .appAccentColorDidChange,
            object: nil
        )
        view.backgroundColor = .systemBackground
        title = "Bath"
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(cancel))

        saveButton.addAction(UIAction { [weak self] _ in self?.save() }, for: .touchUpInside)
        saveButton.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(datePicker)
        view.addSubview(notesField)
        view.addSubview(saveButton)

        NSLayoutConstraint.activate([
            datePicker.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            datePicker.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            datePicker.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),

            notesField.topAnchor.constraint(equalTo: datePicker.bottomAnchor, constant: 12),
            notesField.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            notesField.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            notesField.heightAnchor.constraint(equalToConstant: 44),

            saveButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            saveButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            saveButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            saveButton.heightAnchor.constraint(equalToConstant: 55),
        ])
    }

    @objc private func cancel() {
        dismiss(animated: true)
    }

    @objc private func appAccentDidChange() {
        saveButton.replaceAccentBackground(UserSettings.accentColor.uiColor)
    }

    private func save() {
        let logDate = datePicker.date
        let note = notesField.text?.trimmingCharacters(in: .whitespacesAndNewlines)
        let log = BabyLog(
            type: .bath,
            startDate: logDate,
            endDate: nil,
            notes: note?.isEmpty == false ? note : nil,
            feedingDetail: nil,
            diaperDetail: nil
        )
        LogStore.shared.add(log)
        AppHaptics.success()
        dismiss(animated: true)
    }
}
