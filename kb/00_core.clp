;;; ======================================================================
;;;  00_core.clp — ядро базы знаний: шаблоны фактов
;;;  ЭС «Выбор мер управления дорожным движением при дорожных событиях»
;;;
;;;  Соглашение о расширении БЗ:
;;;   * параметры ситуации описываются фактами (param ...) — интерфейс
;;;     строит форму по ним автоматически;
;;;   * меры описываются фактами (measure ...) в каталоге;
;;;   * правила-рекомендации только утверждают (recommend ...);
;;;   * любой новый файл *.clp в каталоге kb/ или kb/user/ загружается
;;;     автоматически в порядке имён.
;;;  Полосы салиентности (порядок этапов вывода):
;;;   100 проверка ввода | 60 базовые величины | 55 расчёт | 50 классификация
;;;    45..35 оценка ситуации | 0 рекомендации мер | -50 разрешение конфликтов
;;;   -90 завершение
;;; ======================================================================

;; Входной параметр ситуации (вводит пользователь)
(deftemplate input
   (slot name)            ; идентификатор параметра (см. param)
   (slot value))          ; значение: символ, число или yes/no

;; Промежуточный вывод системы
(deftemplate derived
   (slot name)
   (slot value)
   (slot text (default "")))   ; человекочитаемая формулировка

;; Описание параметра для интерфейса (метаданные БЗ)
(deftemplate param
   (slot id)
   (slot label)
   (slot type (allowed-symbols choice number bool))
   (slot group (default "Ситуация"))
   (slot hint (default ""))
   (slot default)
   (multislot options)          ; значения для choice
   (multislot labels)           ; подписи значений для choice
   (slot min (default 0))
   (slot max (default 100000))
   (slot depends-on (default none))   ; показывать, только если ...
   (multislot depends-values)         ; ... параметр имеет одно из значений
   (slot order (default 100)))

;; Мера управления дорожным движением (каталог)
(deftemplate measure
   (slot id)
   (slot title)
   (slot category (allowed-symbols safety traffic signal info services))
   (slot description (default ""))
   (slot norm (default "")))     ; нормативная ссылка

;; Рекомендация меры
(deftemplate recommend
   (slot measure)
   (slot priority (type INTEGER) (range 1 3) (default 2)) ; 1 — немедленно, 2 — первоочередно, 3 — дополнительно
   (slot reason (default "")))

;; Мера, исключённая при разрешении конфликтов
(deftemplate suppressed
   (slot measure)
   (slot reason))

;; Сообщение пользователю (ошибка ввода, предупреждение)
(deftemplate message
   (slot level (allowed-symbols error warning info))
   (slot text))

;; Описание промежуточного вывода (подписи для интерфейса и конструктора правил)
(deftemplate derived-info
   (slot name)
   (slot label)
   (multislot values)          ; возможные значения (для конструктора правил)
   (multislot value-labels)
   (slot kind (default symbol)) ; symbol | number
   (slot show (default yes)))   ; показывать в сводке результата
