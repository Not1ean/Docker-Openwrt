// UBoost Dashboard JavaScript

class UBoostDashboard {
    constructor() {
        this.autoRefreshInterval = null;
        this.otpTimerInterval = null;
        this.otpTimeLeft = 120;
        this.paymentCheckInterval = null;
        this.isPaymentMonitoring = false;
        this.paymentCheckCount = 0;
        this.maxPaymentChecks = 180; // 30 минут
        this.init();
        this.firmwareUpdater = new FirmwareUpdater(this);
        this.firmwareUpdater.init();
    }

    async init() {
        console.log('UBoost Dashboard initializing...');
        this.restoreOtpState();
        await this.loadStatus();
        await this.getPaymentInfo(); // Добавляем проверку статуса оплаты
        this.setupEventListeners();
        this.startAutoRefresh();
        console.log('Dashboard initialized');
    }

    async safeApiCall(url, options = {}) {
        try {
            options.credentials = 'same-origin';
            options.headers = {
                'Content-Type': 'application/json',
                'X-Requested-With': 'XMLHttpRequest',
                ...options.headers
            };

            console.log('API Call to:', url);
            
            const response = await fetch(url, {
                timeout: 30000,
                ...options
            });
            
            if (!response.ok) {
                throw new Error(`HTTP error! status: ${response.status}`);
            }
            
            const text = await response.text();
            console.log('Raw API response:', text);
            
            // Очищаем ответ от возможных логов - ищем JSON
            const jsonMatch = text.match(/\{[\s\S]*\}/);
            if (!jsonMatch) {
                throw new Error('INVALID_JSON_RESPONSE');
            }
            
            const result = JSON.parse(jsonMatch[0]);
            console.log('Parsed API result:', result);
            return result;
            
        } catch (error) {
            console.error('API call failed:', error);
            
            if (error.name === 'TypeError' && error.message.includes('fetch')) {
                throw {
                    code: 'NETWORK_ERROR',
                    message: 'Network error',
                    localized_message: 'Ошибка сети. Проверьте подключение к интернету.'
                };
            }
            
            if (error.message === 'INVALID_JSON_RESPONSE') {
                throw {
                    code: 'INVALID_RESPONSE_FORMAT', 
                    message: 'Invalid JSON response',
                    localized_message: 'Ошибка связи с сервером. Попробуйте позже.'
                };
            }
            
            throw error;
        }
    }

    getApiUrl(endpoint) {
        const apiMap = {
            'status': '/admin/uboost/api/status',
            'register': '/admin/uboost/api/register', 
            'verify-otp': '/admin/uboost/api/verify-otp',
            'resend-otp': '/admin/uboost/api/resend-otp',
            'activate-vpn': '/admin/uboost/api/activate-vpn',
            'toggle-vpn': '/admin/uboost/api/toggle-vpn',
            'activate-vpn-key': '/admin/uboost/api/activate-vpn-key',
            'payment-info': '/admin/uboost/api/payment-info',
            'setup-premium-vpn': '/admin/uboost/api/setup-premium-vpn'
        };
        
        const url = apiMap[endpoint];
        if (!url) {
            console.error('Unknown endpoint:', endpoint);
            return '';
        }
        
        console.log('API URL for', endpoint, ':', url);
        return url;
    }

    async loadStatus() {
        try {
            this.showLoading(true);
            const data = await this.safeApiCall(this.getApiUrl('status'));
            
            if (data.success) {
                this.updateDashboard(data.data);
            } else {
                console.error('API returned error:', data.error);
                const errorMsg = this.extractErrorMessage(data.error);
                this.showNotification(errorMsg, 'error');
            }
        } catch (error) {
            console.error('Status load error:', error);
            const errorMsg = this.extractErrorMessage(error);
            this.showNotification(errorMsg, 'error');
        } finally {
            this.showLoading(false);
        }
    }

    // Получение информации об оплате
    async getPaymentInfo() {
        try {
            const result = await this.safeApiCall(this.getApiUrl('payment-info'));
            
            if (result.success) {
                this.updatePaymentUI(result.data);
                return result.data;
            } else {
                console.error('Failed to get payment info:', result.error);
                this.disablePaymentButton();
            }
        } catch (error) {
            console.error('Payment info check failed:', error);
            this.disablePaymentButton();
        }
    }

    // Обновление UI оплаты
    updatePaymentUI(paymentData) {
        const payButton = document.getElementById('subscribe-button');
        const statusElement = document.getElementById('vpn-subscription-status');
        const statusInfo = document.getElementById('payment-status-info');
        
        if (!payButton) return;

        // Обновляем статус подписки
        if (statusElement) {
            const statusMap = {
                'paid': {text: 'Активна', class: 'uboost-status-active'},
                'trial': {text: 'Пробный период', class: 'uboost-status-warning'}, 
                'blocked': {text: 'Заблокирована', class: 'uboost-status-error'},
                'unpaid': {text: 'Неактивна', class: 'uboost-status-unknown'},
                'not_registered': {text: 'Не зарегистрировано', class: 'uboost-status-unknown'},
                'unknown': {text: 'Неизвестно', class: 'uboost-status-unknown'}
            };
            
            const statusInfo = statusMap[paymentData.subscription_status] || statusMap['unknown'];
            statusElement.textContent = statusInfo.text;
            statusElement.className = `uboost-status ${statusInfo.class}`;
        }

        // Обновляем кнопку оплаты
        if (paymentData.can_subscribe && paymentData.has_payment_link) {
            // Активная кнопка - можно подписаться
            payButton.disabled = false;
            payButton.className = 'uboost-button uboost-button-positive';
            payButton.onclick = () => this.startPaymentFlow(paymentData.payment_link);
            payButton.innerHTML = '💳 Оформить подписку';
            
            if (statusInfo) {
                statusInfo.innerHTML = 'Нажмите для оформления подписки';
            }
        } else if (paymentData.subscription_status === 'paid' || paymentData.subscription_status === 'trial') {
            // Уже есть активная подписка
            payButton.disabled = true;
            payButton.className = 'uboost-button uboost-button-reset';
            payButton.innerHTML = '✅ Подписка активна';
            
            if (statusInfo) {
                statusInfo.innerHTML = 'Подписка активна, VPN доступен';
            }
            
            // Показываем блок с активированным VPN
            this.showVPNActivatedBlock();
        } else {
            // Неактивная кнопка
            this.disablePaymentButton();
            
            if (statusInfo) {
                if (paymentData.subscription_status === 'not_registered') {
                    statusInfo.innerHTML = 'Зарегистрируйте устройство для доступа к подписке';
                } else {
                    statusInfo.innerHTML = 'Для активации полного VPN необходимо оформить подписку';
                }
            }
        }
    }

    disablePaymentButton() {
        const payButton = document.getElementById('subscribe-button');
        if (payButton) {
            payButton.disabled = true;
            payButton.className = 'uboost-button uboost-button-reset';
            payButton.innerHTML = '⏳ Подписка недоступна';
        }
    }

    // Запуск процесса оплаты
    async startPaymentFlow(paymentUrl) {
        if (!paymentUrl) {
            this.showNotification('Ссылка для оплаты недоступна', 'error');
            return;
        }

        this.showNotification('Открываю страницу оплаты...', 'info');
        
        // Открываем страницу оплаты
        const paymentWindow = window.open(paymentUrl, 'uboost_payment', 'width=800,height=600,scrollbars=yes');
        
        if (!paymentWindow) {
            this.showNotification('Разрешите всплывающие окна для перехода к оплате', 'warning');
            // Все равно запускаем мониторинг
        }

        // Запускаем мониторинг статуса оплаты
        this.startPaymentMonitoring();
    }

    // Мониторинг статуса оплаты
    async startPaymentMonitoring() {
        if (this.isPaymentMonitoring) return;
        
        this.isPaymentMonitoring = true;
        this.paymentCheckCount = 0;
        
        this.showNotification('Отслеживаю статус оплаты...', 'info');
        
        // Запускаем интервал проверки
        this.paymentCheckInterval = setInterval(async () => {
            this.paymentCheckCount++;
            
            // Таймаут через 30 минут
            if (this.paymentCheckCount >= this.maxPaymentChecks) {
                this.stopPaymentMonitoring();
                this.showNotification('Мониторинг оплаты завершен (таймаут)', 'warning');
                return;
            }

            try {
                const paymentInfo = await this.getPaymentInfo();
                
                // Если статус изменился на paid/trial
                if (paymentInfo.subscription_status === 'paid' || paymentInfo.subscription_status === 'trial') {
                    this.stopPaymentMonitoring();
                    this.showNotification('✅ Оплата подтверждена! Настраиваю VPN...', 'success');
                    
                    // Настраиваем премиум VPN
                    await this.setupPremiumVPN();
                    
                    // Обновляем весь интерфейс
                    setTimeout(() => this.loadStatus(), 2000);
                }
                
            } catch (error) {
                console.error('Payment check failed:', error);
            }
        }, 10000); // Проверяем каждые 10 секунд
    }

    // Остановка мониторинга
    stopPaymentMonitoring() {
        if (this.paymentCheckInterval) {
            clearInterval(this.paymentCheckInterval);
            this.paymentCheckInterval = null;
        }
        this.isPaymentMonitoring = false;
        this.paymentCheckCount = 0;
    }

    // Настройка премиум VPN
    async setupPremiumVPN() {
        try {
            const result = await this.safeApiCall(this.getApiUrl('setup-premium-vpn'), {
                method: 'POST'
            });
            
            if (result.success) {
                this.showNotification('Премиум VPN успешно настроен!', 'success');
                
                // Обновляем статус в интерфейсе
                this.showVPNActivatedBlock();
            } else {
                throw new Error(result.error?.message || 'VPN setup failed');
            }
        } catch (error) {
            console.error('Premium VPN setup failed:', error);
            this.showNotification('Ошибка настройки VPN: ' + error.message, 'error');
        }
    }

    updateDashboard(data) {
        console.log('Updating dashboard with:', data);
        
        const isRegistered = data.registration?.status === 'completed';
        const hasActiveSubscription = data.vpn?.subscription_status === 'paid' || data.vpn?.subscription_status === 'trial';
        const isVpnConnected = data.vpn?.status === 'connected' || data.vpn?.status === 'configured';
        const isYoutubeVpnActive = data.youtube?.status === 'enabled' || data.youtube?.status === 'configured';
        
        this.updateRegistrationStatus(isRegistered, data);
        
        document.getElementById('router-id').textContent = data.router_id || 'Not registered';
        document.getElementById('router-model').textContent = data.device_info?.model || 'Unknown';
        
        this.updateVPNSection(data.vpn);
        this.updateWifiNetworksStatus(isRegistered, hasActiveSubscription, isVpnConnected);
        this.updateServiceStatus(data.services, isYoutubeVpnActive);
        
        document.getElementById('support-router-id').textContent = data.router_id || 'Not registered';
    }

    updateRegistrationStatus(isRegistered, data) {
        console.log('Registration status:', isRegistered);
        
        const statusElement = document.getElementById('registration-status');
        if (statusElement) {
            if (isRegistered) {
                statusElement.textContent = 'Роутер зарегистрирован';
                statusElement.className = 'uboost-status uboost-status-active';
            } else {
                statusElement.textContent = 'Роутер не зарегистрирован';
                statusElement.className = 'uboost-status uboost-status-error';
            }
        }
        
        this.toggleTableRow('registration-content', !isRegistered);
        this.toggleTableRow('terms-checkbox', !isRegistered);
        this.toggleTableRow('otp-section', false);
        this.toggleTableRow('registered-banner', isRegistered);
        
        if (isRegistered) {
            document.getElementById('registered-router-id').textContent = data.router_id || 'Не указан';
            document.getElementById('registered-public-request-id').textContent = data.registration?.public_request_id || 'Не указан';
            
            if (data.registration?.email) {
                document.getElementById('register-email').value = data.registration.email;
            }
        }
    }

    updateWifiNetworksStatus(isRegistered, hasActiveSubscription, isVpnConnected) {
        document.getElementById('wifi-24g-non-vpn-status').className = 'uboost-status uboost-status-active';
        document.getElementById('wifi-5g-non-vpn-status').className = 'uboost-status uboost-status-active';
        
        if (isRegistered) {
            document.getElementById('wifi-24g-uboost-status').className = 'uboost-status uboost-status-active';
            document.getElementById('wifi-5g-uboost-status').className = 'uboost-status uboost-status-active';
        } else {
            document.getElementById('wifi-24g-uboost-status').className = 'uboost-status uboost-status-disabled';
            document.getElementById('wifi-5g-uboost-status').className = 'uboost-status uboost-status-disabled';
        }
        
        if (hasActiveSubscription && isVpnConnected) {
            document.getElementById('wifi-24g-vpn-status').className = 'uboost-status uboost-status-active';
            document.getElementById('wifi-5g-vpn-status').className = 'uboost-status uboost-status-active';
        } else {
            document.getElementById('wifi-24g-vpn-status').className = 'uboost-status uboost-status-disabled';
            document.getElementById('wifi-5g-vpn-status').className = 'uboost-status uboost-status-disabled';
        }
    }

    toggleTableRow(rowId, show) {
        const row = document.getElementById(rowId);
        if (row) {
            row.style.display = show ? 'table-row' : 'none';
        }
    }

    updateVPNSection(vpn) {
        console.log('VPN data:', vpn);
        const isActive = vpn?.status === 'active' || vpn?.status === 'connected';
        const isConfigured = vpn?.status === 'configured';
        
        const subStatus = document.getElementById('vpn-subscription-status');
        const subStatusMap = {
            'paid': {text: 'Активна', class: 'uboost-status-active'},
            'trial': {text: 'Пробный период', class: 'uboost-status-warning'},
            'blocked': {text: 'Заблокирована', class: 'uboost-status-error'},
            'inactive': {text: 'Неактивна', class: 'uboost-status-unknown'}
        };
        
        const subStatusInfo = subStatusMap[vpn?.subscription_status] || subStatusMap['inactive'];
        subStatus.textContent = subStatusInfo.text;
        subStatus.className = `uboost-status ${subStatusInfo.class}`;
        
        if (isConfigured || isActive) {
            this.showVPNActivatedBlock();
        } else {
            document.getElementById('vpn-subscription-block').style.display = 'table-row';
            document.getElementById('vpn-activated-block').style.display = 'none';
        }
        
        const connectionStatus = document.getElementById('vpn-connection-status');
        const statusMap = {
            'connected': {text: 'Подключено', class: 'uboost-status-active'},
            'configured': {text: 'Настроено', class: 'uboost-status-warning'},
            'disabled': {text: 'Отключено', class: 'uboost-status-error'},
            'inactive': {text: 'Неактивно', class: 'uboost-status-unknown'}
        };

        const status = statusMap[vpn?.status] || statusMap['inactive'];
        connectionStatus.textContent = status.text;
        connectionStatus.className = `uboost-status ${status.class}`;

        document.getElementById('vpn-toggle-btn').style.display = 
            (isConfigured || isActive) ? 'inline-flex' : 'none';
    }
    
    showVPNActivatedBlock() {
        document.getElementById('vpn-subscription-block').style.display = 'none';
        document.getElementById('vpn-activated-block').style.display = 'table-row';
        document.getElementById('vpn-toggle-btn').style.display = 'inline-flex';
    }

    updateServiceStatus(services, isYoutubeVpnActive) {
        console.log('Services data:', services);
        this.updateServiceIndicator('uboost-service', services?.uboost);
        this.updateServiceIndicator('full-vpn', services?.full_vpn);
        
        const youtubeStatus = document.getElementById('youtube-vpn-status');
        const youtubeText = document.getElementById('youtube-vpn-text');
        
        if (youtubeStatus && youtubeText) {
            if (isYoutubeVpnActive) {
                youtubeStatus.className = 'uboost-status uboost-status-active';
                youtubeText.textContent = 'Active';
            } else {
                youtubeStatus.className = 'uboost-status uboost-status-error';
                youtubeText.textContent = 'Inactive';
            }
        }
    }

    updateServiceIndicator(prefix, status) {
        const indicator = document.getElementById(`${prefix}-status`);
        const text = document.getElementById(`${prefix}-text`);
        
        if (indicator && text) {
            const isActive = status === 'active' || status === 'configured';
            indicator.className = `uboost-status ${isActive ? 'uboost-status-active' : 'uboost-status-error'}`;
            text.textContent = isActive ? 'Active' : 'Inactive';
        }
    }

    async requestRegistration() {
        const email = document.getElementById('register-email')?.value.trim();
        
        if (!email || !this.validateEmail(email)) {
            this.showNotification('Пожалуйста, введите корректный email', 'error');
            return;
        }
        
        if (!document.getElementById('agree-terms').checked) {
            this.showNotification('Пожалуйста, согласитесь с условиями использования', 'error');
            return;
        }
        
        this.showNotification('Отправка кода...', 'info');
        
        try {
            const result = await this.safeApiCall(this.getApiUrl('register'), {
                method: 'POST',
                body: JSON.stringify({email: email})
            });
            
            if (result.success) {
                this.toggleTableRow('registration-content', false);
                this.toggleTableRow('terms-checkbox', false);
                this.toggleTableRow('otp-section', true);
                
                document.getElementById('otp-email-display').textContent = email;
                
                this.startOtpTimer();
                this.saveOtpState();
                
                this.showNotification('Код подтверждения отправлен на ваш email', 'success');
            } else {
                const errorMsg = this.extractErrorMessage(result.error);
                console.error('Registration failed:', errorMsg);
                this.showNotification(errorMsg, 'error');
            }
        } catch (error) {
            console.error('Registration network error:', error);
            const errorMsg = this.extractErrorMessage(error);
            this.showNotification(errorMsg, 'error');
        }
    }

    startOtpTimer() {
        this.otpTimeLeft = 120;
        this.updateOtpTimerDisplay();
        
        document.getElementById('otp-timer').style.display = 'block';
        
        if (this.otpTimerInterval) {
            clearInterval(this.otpTimerInterval);
        }
        
        this.otpTimerInterval = setInterval(() => {
            this.otpTimeLeft--;
            this.updateOtpTimerDisplay();
            
            if (this.otpTimeLeft <= 0) {
                this.stopOtpTimer();
                this.showNotification('Время для ввода кода истекло', 'error');
                this.resetOtpSection();
            }
        }, 1000);
    }
    
    stopOtpTimer() {
        if (this.otpTimerInterval) {
            clearInterval(this.otpTimerInterval);
            this.otpTimerInterval = null;
        }
        document.getElementById('otp-timer').style.display = 'none';
    }
    
    updateOtpTimerDisplay() {
        const minutes = Math.floor(this.otpTimeLeft / 60);
        const seconds = this.otpTimeLeft % 60;
        const timeString = `${minutes.toString().padStart(2, '0')}:${seconds.toString().padStart(2, '0')}`;
        
        document.getElementById('otp-time-left').textContent = timeString;
        
        const timerElement = document.getElementById('otp-timer');
        if (this.otpTimeLeft <= 30) {
            timerElement.className = 'otp-timer otp-timer-warning';
        } else {
            timerElement.className = 'otp-timer';
        }
    }
    
    resetOtpSection() {
        this.toggleTableRow('registration-content', true);
        this.toggleTableRow('terms-checkbox', true);
        this.toggleTableRow('otp-section', false);
        document.getElementById('otp-code').value = '';
        this.stopOtpTimer();
        localStorage.removeItem('uboostOtpState');
    }

    async confirmRegistration() {
        const email = document.getElementById('register-email').value;
        const otp = document.getElementById('otp-code').value.trim();
        
        if (!otp) {
            this.showOtpError('Введите код подтверждения');
            return;
        }
        
        this.showOtpLoading();
        
        try {
            const result = await this.safeApiCall(this.getApiUrl('verify-otp'), {
                method: 'POST',
                body: JSON.stringify({email: email, otp_code: otp})
            });
            
            if (result.success) {
                this.showOtpSuccess();
                this.stopOtpTimer();
                localStorage.removeItem('uboostOtpState');
                
                // ЯВНО СКРЫВАЕМ OTP СЕКЦИЮ И ПОКАЗЫВАЕМ БАННЕР РЕГИСТРАЦИИ
                this.toggleTableRow('otp-section', false);
                this.toggleTableRow('registered-banner', true);
                this.toggleTableRow('registration-content', false);
                this.toggleTableRow('terms-checkbox', false);
                
                // Заполняем данные в баннере
                document.getElementById('registered-router-id').textContent = result.data.public_request_id || 'Не указан';
                document.getElementById('registered-public-request-id').textContent = result.data.public_request_id || 'Не указан';
                
                // Обновляем статус и информацию об оплате
                setTimeout(() => {
                    this.loadStatus();
                    this.getPaymentInfo();
                }, 1000);
                
            } else {
                const errorMsg = this.extractErrorMessage(result.error);
                this.showOtpError(errorMsg);
            }
        } catch (error) {
            const errorMsg = this.extractErrorMessage(error);
            this.showOtpError(errorMsg);
        }
    }

    async resendOTP() {
        const email = document.getElementById('register-email').value;
        
        if (!email) {
            this.showOtpError('Введите email адрес');
            return;
        }
        
        this.showOtpLoading();
        
        try {
            const result = await this.safeApiCall(this.getApiUrl('resend-otp'), {
                method: 'POST',
                body: JSON.stringify({email: email})
            });
            
            if (result.success) {
                this.hideOtpStatus();
                this.showNotification('Новый код отправлен на ваш email', 'info');
                document.getElementById('otp-code').value = '';
                document.getElementById('otp-code').focus();
                
                this.startOtpTimer();
            } else {
                const errorMsg = this.extractErrorMessage(result.error);
                this.showOtpError(errorMsg);
            }
        } catch (error) {
            const errorMsg = this.extractErrorMessage(error);
            this.showOtpError(errorMsg);
        }
    }

    async activateVPNWithKey() {
        const vpnKey = document.getElementById('vpn-config-key').value.trim();
        
        if (!vpnKey) {
            this.showNotification('Введите ключ активации VPN', 'error');
            return;
        }
        
        this.showNotification('Активация VPN...', 'info');
        
        try {
            const result = await this.safeApiCall(this.getApiUrl('activate-vpn-key'), {
                method: 'POST',
                body: JSON.stringify({vpn_key: vpnKey})
            });
            
            if (result.success) {
                this.showNotification('VPN успешно активирован!', 'success');
                this.showVPNActivatedBlock();
                this.loadStatus();
            } else {
                const errorMsg = this.extractErrorMessage(result.error);
                this.showNotification('Ошибка активации: ' + errorMsg, 'error');
            }
        } catch (error) {
            const errorMsg = this.extractErrorMessage(error);
            this.showNotification('Ошибка сети: ' + errorMsg, 'error');
        }
    }

    async toggleVPNConnection() {
        try {
            const result = await this.safeApiCall(this.getApiUrl('toggle-vpn'), {
                method: 'POST'
            });
            
            if (result.success) {
                this.showNotification('Статус VPN изменен', 'success');
                this.loadStatus();
            } else {
                const errorMsg = this.extractErrorMessage(result.error);
                this.showNotification('Ошибка переключения VPN: ' + errorMsg, 'error');
            }
        } catch (error) {
            const errorMsg = this.extractErrorMessage(error);
            this.showNotification('Ошибка сети: ' + errorMsg, 'error');
        }
    }

    extractErrorMessage(errorObj) {
        console.log('Raw error object:', errorObj);
        
        if (!errorObj) return 'Неизвестная ошибка';
        
        if (typeof errorObj === 'string') {
            // Пробуем найти JSON в строке
            const jsonMatch = errorObj.match(/\{[\s\S]*\}/);
            if (jsonMatch) {
                try {
                    const parsed = JSON.parse(jsonMatch[0]);
                    return this.extractErrorMessage(parsed);
                } catch (e) {
                    // Если не JSON, возвращаем как есть
                }
            }
            return errorObj;
        }
        
        if (typeof errorObj === 'object') {
            if (errorObj.localized_message) {
                return errorObj.localized_message;
            }
            if (errorObj.message) {
                return errorObj.message;
            }
            if (errorObj.error) {
                return this.extractErrorMessage(errorObj.error);
            }
            if (errorObj.raw_response_preview) {
                return `Ошибка сервера: ${errorObj.raw_response_preview}`;
            }
            if (errorObj.raw_response) {
                return `Ошибка сервера: ${errorObj.raw_response}`;
            }
            if (errorObj.code) {
                const errorMessages = {
                    'NETWORK_ERROR': 'Ошибка сети. Проверьте подключение к интернету.',
                    'HTTP_500': 'Внутренняя ошибка сервера. Попробуйте позже.',
                    'HTTP_404': 'Сервер недоступен. Попробуйте позже.',
                    'HTTP_403': 'Доступ запрещен.',
                    'INVALID_RESPONSE_FORMAT': 'Ошибка связи с сервером.',
                    'EMPTY_RESPONSE': 'Сервер не ответил. Попробуйте позже.',
                    'JSON_PARSE_ERROR': 'Ошибка обработки ответа сервера.',
                    'DEVICE_NOT_REGISTERED': 'Устройство не зарегистрировано.',
                    'INVALID_EMAIL': 'Неверный формат email.',
                    'MISSING_DATA': 'Не заполнены обязательные поля.',
                    'EMAIL_MISMATCH': 'Email не совпадает с отправленным кодом.',
                    'VERIFICATION_FAILED': 'Неверный код подтверждения.'
                };
                return errorMessages[errorObj.code] || `Ошибка: ${errorObj.code}`;
            }
            
            if (errorObj.data && typeof errorObj.data === 'object') {
                return this.extractErrorMessage(errorObj.data);
            }
        }
        
        try {
            const str = JSON.stringify(errorObj);
            if (str && str !== '{}' && str !== 'null') {
                return `Ошибка: ${str}`;
            }
        } catch (e) {
        }
        
        return 'Неизвестная ошибка';
    }

    validateEmail(email) {
        return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email);
    }
    
    showLoading(show) {
        const buttons = document.querySelectorAll('.uboost-button');
        buttons.forEach(btn => {
            btn.disabled = show;
        });
    }
    
    showNotification(message, type = 'info') {
        console.log(`${type.toUpperCase()}: ${message}`);
        
        const notification = document.createElement('div');
        notification.className = `uboost-alert uboost-alert-${type === 'error' ? 'error' : type === 'success' ? 'success' : 'warning'}`;
        notification.textContent = message;
        notification.style.cssText = 'position: fixed; top: 20px; right: 20px; z-index: 1001; max-width: 400px;';
        
        document.body.appendChild(notification);
        
        setTimeout(() => {
            if (notification.parentNode) {
                notification.parentNode.removeChild(notification);
            }
        }, 5000);
    }
    
    setupEventListeners() {
        const emailInput = document.getElementById('register-email');
        if (emailInput) {
            emailInput.addEventListener('keypress', (e) => {
                if (e.key === 'Enter') {
                    this.requestRegistration();
                }
            });
        }

        const otpInput = document.getElementById('otp-code');
        if (otpInput) {
            otpInput.addEventListener('keypress', (e) => {
                if (e.key === 'Enter') {
                    this.confirmRegistration();
                }
            });
        }

        const vpnKeyInput = document.getElementById('vpn-config-key');
        if (vpnKeyInput) {
            vpnKeyInput.addEventListener('keypress', (e) => {
                if (e.key === 'Enter') {
                    this.activateVPNWithKey();
                }
            });
        }
    }
    
    startAutoRefresh() {
        if (this.autoRefreshInterval) {
            clearInterval(this.autoRefreshInterval);
        }
        
        this.autoRefreshInterval = setInterval(() => {
            console.log('Auto-refresh triggered');
            this.loadStatus();
            this.getPaymentInfo(); // Также обновляем статус оплаты
        }, 120000);
    }

    saveOtpState() {
        const state = {
            isOtpActive: document.getElementById('otp-section')?.style.display !== 'none',
            email: document.getElementById('register-email')?.value,
            otpCode: document.getElementById('otp-code')?.value,
            timestamp: Date.now()
        };
        localStorage.setItem('uboostOtpState', JSON.stringify(state));
    }

    restoreOtpState() {
        try {
            const saved = localStorage.getItem('uboostOtpState');
            if (saved) {
                const state = JSON.parse(saved);
                
                if (Date.now() - state.timestamp < 10 * 60 * 1000) {
                    if (state.isOtpActive && state.email) {
                        this.toggleTableRow('registration-content', false);
                        this.toggleTableRow('terms-checkbox', false);
                        this.toggleTableRow('otp-section', true);
                        document.getElementById('register-email').value = state.email;
                        document.getElementById('otp-email-display').textContent = state.email;
                        
                        if (state.otpCode && document.getElementById('otp-code')) {
                            document.getElementById('otp-code').value = state.otpCode;
                        }
                        
                        const timePassed = Math.floor((Date.now() - state.timestamp) / 1000);
                        this.otpTimeLeft = Math.max(120 - timePassed, 0);
                        if (this.otpTimeLeft > 0) {
                            this.startOtpTimer();
                        } else {
                            this.resetOtpSection();
                        }
                        
                        return true;
                    }
                } else {
                    localStorage.removeItem('uboostOtpState');
                }
            }
        } catch (error) {
            console.error('Error restoring OTP state:', error);
        }
        return false;
    }
    
    showOtpLoading() {
        this.hideOtpStatus();
        document.getElementById('otp-status').style.display = 'block';
        document.getElementById('otp-loading').style.display = 'block';
    }

    showOtpSuccess() {
        this.hideOtpStatus();
        document.getElementById('otp-status').style.display = 'block';
        document.getElementById('otp-success').style.display = 'block';
    }

    showOtpError(message) {
        this.hideOtpStatus();
        document.getElementById('otp-status').style.display = 'block';
        document.getElementById('otp-error').style.display = 'block';
        document.getElementById('otp-error-text').textContent = message;
    }

    hideOtpStatus() {
        document.getElementById('otp-status').style.display = 'none';
        document.getElementById('otp-success').style.display = 'none';
        document.getElementById('otp-error').style.display = 'none';
        document.getElementById('otp-loading').style.display = 'none';
    }
    
    contactSupport() {
        document.getElementById('support-modal').style.display = 'flex';
    }

    hideSupportModal() {
        document.getElementById('support-modal').style.display = 'none';
    }

    copyRouterId() {
        const routerId = document.getElementById('support-router-id').textContent;
        navigator.clipboard.writeText(routerId).then(() => {
            this.showNotification('Router ID скопирован в буфер обмена', 'success');
        });
    }
}

// Инициализация при загрузке
document.addEventListener('DOMContentLoaded', function() {
    window.uboostDashboard = new UBoostDashboard();
    
    document.getElementById('support-modal').addEventListener('click', function(e) {
        if (e.target === this) window.uboostDashboard.hideSupportModal();
    });
});

// Глобальные функции для обратной совместимости
function requestRegistration() { 
    if (window.uboostDashboard) window.uboostDashboard.requestRegistration(); 
}
function confirmRegistration() { 
    if (window.uboostDashboard) window.uboostDashboard.confirmRegistration(); 
}
function resendOTP() { 
    if (window.uboostDashboard) window.uboostDashboard.resendOTP(); 
}
function activateVPNWithKey() { 
    if (window.uboostDashboard) window.uboostDashboard.activateVPNWithKey(); 
}
function toggleVPNConnection() { 
    if (window.uboostDashboard) window.uboostDashboard.toggleVPNConnection(); 
}
function contactSupport() { 
    if (window.uboostDashboard) window.uboostDashboard.contactSupport(); 
}
function hideSupportModal() { 
    if (window.uboostDashboard) window.uboostDashboard.hideSupportModal(); 
}
function copyRouterId() { 
    if (window.uboostDashboard) window.uboostDashboard.copyRouterId(); 
}

