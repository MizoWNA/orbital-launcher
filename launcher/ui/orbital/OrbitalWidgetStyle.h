// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QString>

// Stylesheet that makes the remaining classic Widgets windows (message boxes, the game log/console, editors,
// wizards) match Orbital: deep glass-navy surfaces, soft borders, rounded controls, accent focus rings.
inline QString orbitalWidgetStyleSheet(const QString& accent = "#4f9dff")
{
    return QString(R"QSS(
QDialog, QMessageBox, QWizard, QMainWindow, QMdiSubWindow, QStackedWidget > QWidget#page { background: #0d111a; color: #f3f5fa; }
QWidget { color: #f3f5fa; selection-background-color: %1; selection-color: #0a0d16; }
QDialog QWidget, QMainWindow > QWidget { font-size: 13px; }
QLabel { background: transparent; }
QLabel a, QTextBrowser { color: %1; }
QToolTip { background: #161b28; color: #f3f5fa; border: 1px solid rgba(255,255,255,0.14); padding: 5px 8px; border-radius: 8px; }

QPushButton, QToolButton, QDialogButtonBox QPushButton {
    background: rgba(255,255,255,0.09); color: #f3f5fa; border: 1px solid rgba(255,255,255,0.10);
    border-radius: 10px; padding: 7px 18px; min-height: 18px; }
QPushButton:hover, QToolButton:hover { background: rgba(255,255,255,0.16); }
QPushButton:pressed, QToolButton:pressed { background: rgba(255,255,255,0.22); }
QPushButton:focus, QToolButton:focus { border: 2px solid %1; padding: 6px 17px; }
QPushButton:default { background: #f3f5fa; color: #0a0d16; border-color: #f3f5fa; }
QPushButton:default:hover { background: #ffffff; }
QPushButton:disabled, QToolButton:disabled { background: rgba(255,255,255,0.04); color: rgba(243,245,250,0.35); border-color: transparent; }
QPushButton::menu-indicator { subcontrol-position: right center; right: 6px; }

QLineEdit, QPlainTextEdit, QTextEdit, QTextBrowser, QSpinBox, QDoubleSpinBox, QComboBox, QAbstractScrollArea {
    background: rgba(255,255,255,0.05); border: 1px solid rgba(255,255,255,0.12); border-radius: 10px; padding: 5px 8px; }
QPlainTextEdit, QTextEdit, QTextBrowser { background: #080b12; }
QLineEdit:focus, QPlainTextEdit:focus, QTextEdit:focus, QSpinBox:focus, QDoubleSpinBox:focus, QComboBox:focus { border: 1px solid %1; }
QComboBox { padding-right: 24px; }
QComboBox::drop-down { border: none; width: 22px; }
QComboBox QAbstractItemView, QMenu { background: #141926; border: 1px solid rgba(255,255,255,0.14); border-radius: 10px; padding: 4px; outline: 0; }
QComboBox QAbstractItemView::item, QMenu::item { padding: 6px 14px; border-radius: 7px; }
QComboBox QAbstractItemView::item:selected, QMenu::item:selected { background: rgba(255,255,255,0.14); color: #f3f5fa; }
QMenu::separator { height: 1px; background: rgba(255,255,255,0.10); margin: 4px 8px; }

QCheckBox, QRadioButton { spacing: 8px; background: transparent; }
QCheckBox::indicator, QRadioButton::indicator { width: 16px; height: 16px; border: 1px solid rgba(255,255,255,0.3); background: rgba(255,255,255,0.05); border-radius: 5px; }
QRadioButton::indicator { border-radius: 9px; }
QCheckBox::indicator:checked, QRadioButton::indicator:checked { background: %1; border-color: %1; }
QCheckBox::indicator:focus, QRadioButton::indicator:focus { border: 2px solid %1; }

QListView, QListWidget, QTreeView, QTreeWidget, QTableView, QTableWidget {
    background: rgba(255,255,255,0.03); alternate-background-color: rgba(255,255,255,0.03);
    border: 1px solid rgba(255,255,255,0.10); border-radius: 10px; outline: 0; }
QListView::item, QTreeView::item, QTableView::item { padding: 5px 6px; border-radius: 7px; }
QListView::item:hover, QTreeView::item:hover, QTableView::item:hover { background: rgba(255,255,255,0.07); }
QListView::item:selected, QTreeView::item:selected, QTableView::item:selected { background: rgba(79,157,255,0.30); color: #f3f5fa; }
QHeaderView::section { background: rgba(255,255,255,0.06); color: rgba(243,245,250,0.74); border: none; padding: 6px 8px; }

QTabWidget::pane { border: 1px solid rgba(255,255,255,0.10); border-radius: 10px; top: -1px; }
QTabBar::tab { background: transparent; color: rgba(243,245,250,0.6); padding: 7px 16px; border-radius: 10px; margin: 2px; }
QTabBar::tab:hover { background: rgba(255,255,255,0.08); }
QTabBar::tab:selected { background: rgba(255,255,255,0.14); color: #f3f5fa; }
QGroupBox { border: 1px solid rgba(255,255,255,0.10); border-radius: 12px; margin-top: 14px; padding-top: 10px; }
QGroupBox::title { subcontrol-origin: margin; left: 12px; padding: 0 6px; color: rgba(243,245,250,0.74); }

QScrollBar:vertical { background: transparent; width: 12px; margin: 2px; }
QScrollBar:horizontal { background: transparent; height: 12px; margin: 2px; }
QScrollBar::handle:vertical, QScrollBar::handle:horizontal { background: rgba(255,255,255,0.22); border-radius: 4px; min-height: 28px; min-width: 28px; }
QScrollBar::handle:hover { background: rgba(255,255,255,0.36); }
QScrollBar::add-line, QScrollBar::sub-line, QScrollBar::add-page, QScrollBar::sub-page { background: none; border: none; height: 0; width: 0; }
QProgressBar { background: rgba(255,255,255,0.08); border: none; border-radius: 6px; text-align: center; min-height: 12px; }
QProgressBar::chunk { background: %1; border-radius: 6px; }
QSlider::groove:horizontal { height: 4px; background: rgba(255,255,255,0.14); border-radius: 2px; }
QSlider::handle:horizontal { background: #f3f5fa; width: 14px; margin: -5px 0; border-radius: 7px; }
QSplitter::handle { background: rgba(255,255,255,0.06); }
QStatusBar, QToolBar { background: transparent; border: none; }
)QSS").arg(accent);
}
