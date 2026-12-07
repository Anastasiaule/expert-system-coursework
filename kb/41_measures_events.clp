;;; 41_measures_events.clp — меры для конкретных типов событий (салиентность 0)

;; --- ДТП и неисправное ТС ---
(defrule M09-dtp-victims "ДТП с пострадавшими — вызвать скорую помощь и ДПС"
   (input (name event) (value dtp))
   (input (name victims) (value yes))
   =>
   (assert (recommend (measure M-EMS) (priority 1) (reason "Есть пострадавшие — нужна медицинская помощь")))
   (assert (recommend (measure M-POLICE) (priority 1)
      (reason "ДТП с пострадавшими оформляет ДПС; до её прибытия ТС не перемещают"))))

(defrule M10-dtp-clear "ДТП без пострадавших — освободить проезжую часть после фотофиксации"
   (input (name event) (value dtp))
   (input (name victims) (value no))
   (derived (name blockage) (value partial|full))
   =>
   (assert (recommend (measure M-CLEAR) (priority 1)
      (reason "Пострадавших нет — по п. 2.6.1 ПДД участники обязаны освободить проезжую часть"))))

(defrule M11-tow "ТС заблокировало полосу дольше 30 минут — вызвать эвакуатор"
   (input (name event) (value dtp|breakdown))
   (derived (name blockage) (value partial|full))
   (input (name duration) (value medium|long))
   =>
   (assert (recommend (measure M-TOW) (priority 2)
      (reason "ТС не может быть убрано своим ходом — требуется эвакуатор"))))

;; --- Открытый люк ---
(defrule M12-manhole "Открытый люк или провал — дорожная служба и ограничение скорости"
   (input (name event) (value manhole))
   =>
   (assert (recommend (measure M-ROADSERV) (priority 1)
      (reason "Дефект нужно оградить и устранить: он опасен для ТС и пешеходов")))
   (assert (recommend (measure M-SPEED) (priority 1)
      (reason "Дефект объезжают на малой скорости"))))

;; --- Дорожные работы ---
(defrule M13-works-night "Работы в час пик вызывают затор — перенести на ночь"
   (input (name event) (value roadworks))
   (input (name period) (value peak))
   (derived (name impact) (value high|critical))
   =>
   (assert (recommend (measure M-NIGHT) (priority 2)
      (reason "Плановые работы можно сдвинуть: ночью интенсивность в 3–5 раз ниже"))))

;; --- Отказ светофора ---
(defrule M14-sf-repair "Отказ светофорного объекта — вызвать аварийную бригаду"
   (input (name event) (value signal-failure))
   =>
   (assert (recommend (measure M-SIGNAL-REPAIR) (priority 1)
      (reason "Светофор нужно восстановить как можно быстрее"))))

(defrule M15-sf-manual "Отказ светофора в час пик или при плотном потоке — ручное регулирование"
   (input (name event) (value signal-failure))
   (or (derived (name saturation) (value saturated|overload|blocked))
       (input (name period) (value peak)))
   =>
   (assert (recommend (measure M-MANUAL) (priority 1)
      (reason "При плотном потоке перекрёсток без регулирования быстро блокируется"))))

(defrule M16-sf-flash "Отказ светофора при свободном потоке — жёлтое мигание"
   (input (name event) (value signal-failure))
   (derived (name saturation) (value stable))
   =>
   (assert (recommend (measure M-SIGNAL-FLASH) (priority 1)
      (reason "При невысокой загрузке перекрёсток справится как нерегулируемый"))))

;; --- Спецтранспорт ---
(defrule M17-em-corridor-lane "Спецтранспорт на многополосной дороге — «коридор» между рядами"
   (input (name event) (value emergency))
   (input (name lanes-total) (value ?t&:(>= ?t 2)))
   =>
   (assert (recommend (measure M-CORRIDOR-LANE) (priority 1)
      (reason "При двух и более полосах «коридор» — самый быстрый путь для спецтранспорта"))))

(defrule M18-em-green "Спецтранспорт на участке с АСУДД — «зелёная улица»"
   (input (name event) (value emergency))
   (input (name asudd) (value yes))
   =>
   (assert (recommend (measure M-CORRIDOR) (priority 1)
      (reason "АСУДД позволяет заранее включить зелёный по маршруту следования"))))

;; --- Погода ---
(defrule M19-deice "Гололёд — противогололёдная обработка"
   (input (name weather) (value ice))
   =>
   (assert (recommend (measure M-DEICE) (priority 1)
      (reason "Гололёд — главный фактор вторичных ДТП при торможении перед событием"))))
