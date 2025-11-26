/**
 * UBoost Firmware Update Manager
 */

class FirmwareUpdater {
    constructor(dashboard) {
        this.dashboard = dashboard;
        this.updateCheckInProgress = false;
        this.updateInProgress = false;
        this.updateData = null;
    }

    async checkFirmwareUpdate() {
        if (this.updateCheckInProgress) return;
        
        this.updateCheckInProgress = true;
        const checkBtn = document.getElementById('check-update-btn');
        if (checkBtn) {
            checkBtn.disabled = true;
            checkBtn.textContent = 'Проверка...';
        }
        
        try {
            const response = await fetch('/cgi-bin/luci/admin/uboost/api/check-update');
            
            if (!response.ok) {
                throw new Error(`HTTP error! status: ${response.status}`);
            }
            
            const text = await response.text();
            const data = JSON.parse(text);
            
            if (data && typeof data === 'object') {
                this.updateFirmwareUI(data);
                this.dashboard.showNotification('Проверка обновлений завершена', 'success');
            } else {
                throw new Error('Invalid response format');
            }
        } catch (error) {
            console.error('Firmware check failed:', error);
            this.dashboard.showNotification('Ошибка проверки обновлений', 'error');
            this.setFirmwareStatus('error', 'Ошибка проверки');
        } finally {
            this.updateCheckInProgress = false;
            if (checkBtn) {
                checkBtn.disabled = false;
                checkBtn.textContent = 'Проверить обновления';
            }
        }
    }

    updateFirmwareUI(data) {
        const currentVer = data.current_version || '1.0.0.0';
        const availableVer = data.available_version;
        const updateAvailable = data.update_available === true;

        console.log('Firmware update data:', data);

        // Обновляем информацию о версиях
        const currentVersionEl = document.getElementById('current-version');
        const availableVersionEl = document.getElementById('available-version');
        const versionInfoEl = document.getElementById('firmware-version-info');
        const modalAvailableVersion = document.getElementById('modal-available-version');
        const modalCurrentVersion = document.getElementById('modal-current-version');
        const modalNewVersion = document.getElementById('modal-new-version');
        
        if (currentVersionEl) currentVersionEl.textContent = currentVer;
        if (availableVersionEl) availableVersionEl.textContent = availableVer;
        if (modalAvailableVersion && availableVer) modalAvailableVersion.textContent = availableVer;
        if (modalCurrentVersion) modalCurrentVersion.textContent = currentVer;
        if (modalNewVersion && availableVer) modalNewVersion.textContent = availableVer;

        if (versionInfoEl) {
            versionInfoEl.innerHTML = `Текущая версия: <strong>${currentVer}</strong>`;
        }

        const statusElement = document.getElementById('firmware-status');
        const updateActionRow = document.getElementById('update-action-row');
        const availableVersionInfo = document.getElementById('available-version-info');
        
        if (updateAvailable && availableVer) {
            this.setFirmwareStatus('warning', 'Доступно обновление');
            
            if (availableVersionInfo) {
                availableVersionInfo.style.display = 'inline';
                availableVersionInfo.innerHTML = ` → Доступна: <strong>${availableVer}</strong>`;
            }
            
            if (updateActionRow) {
                updateActionRow.style.display = 'table-row';
            }
            
            this.updateData = {
                currentVersion: currentVer,
                availableVersion: availableVer,
                downloadUrl: data.download_url
            };
            
        } else {
            this.setFirmwareStatus('active', 'Обновление не требуется');
            
            if (availableVersionInfo) {
                availableVersionInfo.style.display = 'none';
            }
            
            if (updateActionRow) {
                updateActionRow.style.display = 'none';
            }
        }
    }

    setFirmwareStatus(type, text) {
        const statusElement = document.getElementById('firmware-status');
        if (!statusElement) return;
        
        const statusClasses = {
            active: 'uboost-status uboost-status-active',
            warning: 'uboost-status uboost-status-warning',
            error: 'uboost-status uboost-status-error',
            unknown: 'uboost-status uboost-status-unknown'
        };
        
        statusElement.textContent = text;
        statusElement.className = statusClasses[type] || statusClasses.unknown;
    }

    showUpdateModal() {
        if (!this.updateData) {
            this.dashboard.showNotification('Нет данных об обновлении', 'error');
            return;
        }
        
        const modalRouterId = document.getElementById('modal-router-id');
        const modalRequestId = document.getElementById('modal-request-id');
        const modalCurrentVersion = document.getElementById('modal-current-version');
        const modalNewVersion = document.getElementById('modal-new-version');
        
        if (modalRouterId) modalRouterId.textContent = document.getElementById('router-id')?.textContent || '-';
        if (modalRequestId) modalRequestId.textContent = document.getElementById('registered-router-id')?.textContent || '-';
        if (modalCurrentVersion) modalCurrentVersion.textContent = this.updateData.currentVersion;
        if (modalNewVersion) modalNewVersion.textContent = this.updateData.availableVersion;
        
        const modal = document.getElementById('update-modal');
        if (modal) modal.style.display = 'flex';
    }

    hideUpdateModal() {
        const modal = document.getElementById('update-modal');
        if (modal) modal.style.display = 'none';
        this.resetProgress();
    }

    async startFirmwareUpdate() {
        if (this.updateInProgress) return;
        
        this.updateInProgress = true;
        const startBtn = document.getElementById('start-update-btn');
        const progressSection = document.getElementById('update-progress');
        
        if (startBtn) {
            startBtn.disabled = true;
            startBtn.textContent = 'Подготовка...';
        }
        
        if (progressSection) {
            progressSection.style.display = 'block';
        }
        
        try {
            // Фаза 1: Подготовка
            this.updateProgress(10, 'Создание резервной копии данных...');
            
            // Фаза 2: Запуск реального обновления
            this.updateProgress(30, 'Запуск процесса обновления...');
            
            // Реальный вызов API
            const response = await fetch('/cgi-bin/luci/admin/uboost/api/start-update');
            
            if (!response.ok) {
                throw new Error(`HTTP error! status: ${response.status}`);
            }
            
            const result = await response.json();
            
            if (result.success) {
                this.updateProgress(100, 'Обновление запущено! Роутер перезагрузится через 10 секунд...');
                this.dashboard.showNotification('Обновление успешно запущено', 'success');
                
                // Автоперезагрузка через 10 секунд
                setTimeout(() => {
                    this.dashboard.showNotification('Роутер перезагружается...', 'info');
                }, 10000);
            } else {
                throw new Error(result.error || 'Update failed');
            }
            
        } catch (error) {
            console.error('Firmware update failed:', error);
            this.dashboard.showNotification('Ошибка при обновлении: ' + error.message, 'error');
            this.updateProgress(0, 'Ошибка обновления');
            
            // Разблокируем кнопку при ошибке
            if (startBtn) {
                startBtn.disabled = false;
                startBtn.textContent = 'Начать обновление';
            }
        } finally {
            this.updateInProgress = false;
        }
    }

    updateProgress(percent, text) {
        const progressBar = document.getElementById('progress-bar');
        const progressText = document.getElementById('progress-text');
        
        if (progressBar) progressBar.style.width = percent + '%';
        if (progressText) progressText.textContent = text;
    }

    resetProgress() {
        this.updateProgress(0, '');
        const progressSection = document.getElementById('update-progress');
        if (progressSection) progressSection.style.display = 'none';
        
        const startBtn = document.getElementById('start-update-btn');
        if (startBtn) {
            startBtn.disabled = false;
            startBtn.textContent = 'Начать обновление';
        }
    }

    delay(ms) {
        return new Promise(resolve => setTimeout(resolve, ms));
    }

    init() {
        console.log('FirmwareUpdater initialized');
        setTimeout(() => this.checkFirmwareUpdate(), 2000);
    }
}

// Глобальные функции
window.checkFirmwareUpdate = function() {
    window.uboostDashboard?.firmwareUpdater?.checkFirmwareUpdate();
};

window.showUpdateModal = function() {
    window.uboostDashboard?.firmwareUpdater?.showUpdateModal();
};

window.hideUpdateModal = function() {
    window.uboostDashboard?.firmwareUpdater?.hideUpdateModal();
};

window.startFirmwareUpdate = function() {
    window.uboostDashboard?.firmwareUpdater?.startFirmwareUpdate();
};

// Автоматическая инициализация при загрузке
document.addEventListener('DOMContentLoaded', function() {
    console.log('DOM loaded, waiting for dashboard initialization...');
    
    // Ждем инициализации dashboard и затем инициализируем FirmwareUpdater
    const initFirmwareUpdater = () => {
        if (window.uboostDashboard) {
            window.uboostDashboard.firmwareUpdater = new FirmwareUpdater(window.uboostDashboard);
            window.uboostDashboard.firmwareUpdater.init();
            console.log('FirmwareUpdater initialized successfully');
        } else {
            setTimeout(initFirmwareUpdater, 100);
        }
    };
    
    initFirmwareUpdater();
});
