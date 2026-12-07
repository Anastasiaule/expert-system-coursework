;;; 20_derivation.clp — базовые величины и расчёт загрузки участка (салиентность 60–50)
;;; P = (n − b) · Pпол · Kм · Kп · Kс,   z = N / P

;; --- Пропускная способность полосы ---
(defrule D01-cap-magistral "Магистральная улица: пропускная способность полосы 1800 авт/ч"
   (declare (salience 60))
   (input (name road-category) (value magistral))
   =>
   (assert (derived (name lane-cap) (value 1800) (text "1800 авт/ч на полосу"))))

(defrule D02-cap-local "Улица местного значения: пропускная способность полосы 1200 авт/ч"
   (declare (salience 60))
   (input (name road-category) (value local))
   =>
   (assert (derived (name lane-cap) (value 1200) (text "1200 авт/ч на полосу"))))

;; --- Коэффициент места события ---
(defrule D03-loc-segment "Перегон: место не снижает пропускную способность (K = 1,0)"
   (declare (salience 60))
   (input (name location) (value segment))
   =>
   (assert (derived (name k-loc) (value 1.0) (text "1,0 (перегон)"))))

(defrule D04-loc-signalized "Регулируемый перекрёсток: доля зелёного ≈ 0,5 (K = 0,5)"
   (declare (salience 60))
   (input (name location) (value signalized))
   =>
   (assert (derived (name k-loc) (value 0.5) (text "0,5 (регулируемый перекрёсток)"))))

(defrule D05-loc-unsignalized "Нерегулируемый перекрёсток: конфликтные потоки (K = 0,7)"
   (declare (salience 60))
   (input (name location) (value unsignalized))
   =>
   (assert (derived (name k-loc) (value 0.7) (text "0,7 (нерегулируемый перекрёсток)"))))

;; --- Коэффициент погоды ---
(defrule D06-weather-clear "Сухое покрытие (K = 1,0)"
   (declare (salience 60))
   (input (name weather) (value clear))
   =>
   (assert (derived (name k-weather) (value 1.0) (text "1,0"))))

(defrule D07-weather-rain "Дождь: пропускная способность ниже на 10 % (K = 0,9)"
   (declare (salience 60))
   (input (name weather) (value rain))
   =>
   (assert (derived (name k-weather) (value 0.9) (text "0,9 (дождь)"))))

(defrule D08-weather-snow "Снегопад: пропускная способность ниже на 20 % (K = 0,8)"
   (declare (salience 60))
   (input (name weather) (value snow))
   =>
   (assert (derived (name k-weather) (value 0.8) (text "0,8 (снегопад)"))))

(defrule D09-weather-ice "Гололёд: пропускная способность ниже на 30 % (K = 0,7)"
   (declare (salience 60))
   (input (name weather) (value ice))
   =>
   (assert (derived (name k-weather) (value 0.7) (text "0,7 (гололёд)"))))

;; --- Блокирование проезжей части ---
(defrule D10-block-none "Полосы не заблокированы"
   (declare (salience 60))
   (input (name lanes-blocked) (value 0))
   =>
   (assert (derived (name blockage) (value none) (text "нет"))))

(defrule D11-block-partial "Заблокирована часть полос — частичное блокирование"
   (declare (salience 60))
   (input (name lanes-total) (value ?t))
   (input (name lanes-blocked) (value ?b&:(> ?b 0)&:(< ?b ?t)))
   =>
   (assert (derived (name blockage) (value partial) (text (str-cat "частичное (" ?b " из " ?t ")")))))

(defrule D12-block-full "Заблокированы все полосы направления — полное перекрытие"
   (declare (salience 60))
   (input (name lanes-total) (value ?t))
   (input (name lanes-blocked) (value ?b&:(= ?b ?t)))
   =>
   (assert (derived (name blockage) (value full) (text "полное"))))

;; --- Коэффициент события ---
(defrule D13-k-rubbernecking "ДТП или неисправное ТС у открытой полосы: водители притормаживают (K = 0,85)"
   (declare (salience 60))
   (input (name event) (value dtp|breakdown))
   (input (name lanes-blocked) (value ?b&:(> ?b 0)))
   =>
   (assert (derived (name k-incident) (value 0.85) (text "0,85 (эффект «зевак»)"))))

(defrule D14-k-signal-failure "Отказ светофора: перекрёсток работает без регулирования (K = 0,7)"
   (declare (salience 60))
   (input (name event) (value signal-failure))
   =>
   (assert (derived (name k-incident) (value 0.7) (text "0,7 (перекрёсток без светофора)"))))

(defrule D15-k-none "Дополнительного снижения пропускной способности нет (K = 1,0)"
   (declare (salience 59))
   (not (derived (name k-incident)))
   =>
   (assert (derived (name k-incident) (value 1.0) (text "1,0"))))

;; --- Расчётная длительность ---
(defrule D16-hours-short "До 30 минут: расчётная длительность 0,25 ч"
   (declare (salience 60))
   (input (name duration) (value short))
   =>
   (assert (derived (name hours) (value 0.25) (text "0,25 ч"))))

(defrule D17-hours-medium "От 30 минут до 2 часов: расчётная длительность 1,25 ч"
   (declare (salience 60))
   (input (name duration) (value medium))
   =>
   (assert (derived (name hours) (value 1.25) (text "1,25 ч"))))

(defrule D18-hours-long "Более 2 часов: расчётная длительность 3 ч"
   (declare (salience 60))
   (input (name duration) (value long))
   =>
   (assert (derived (name hours) (value 3.0) (text "3 ч"))))

;; --- Расчёт пропускной способности и загрузки ---
(defrule C01-capacity "Расчёт остаточной пропускной способности P и загрузки z = N / P"
   (declare (salience 55))
   (input (name lanes-total) (value ?lt))
   (input (name lanes-blocked) (value ?lb&:(<= ?lb ?lt)))
   (input (name intensity) (value ?n))
   (derived (name lane-cap) (value ?c))
   (derived (name k-loc) (value ?kl))
   (derived (name k-weather) (value ?kw))
   (derived (name k-incident) (value ?ki))
   =>
   (bind ?base (* ?lt ?c ?kl ?kw))
   (bind ?rem (round (* (- ?lt ?lb) ?c ?kl ?kw ?ki)))
   (assert (derived (name cap-base) (value (round ?base)) (text (str-cat (round ?base) " авт/ч"))))
   (assert (derived (name cap-rem) (value ?rem) (text (str-cat ?rem " авт/ч"))))
   (bind ?zb (/ (round (* 100 (/ ?n ?base))) 100.0))
   (assert (derived (name z-base) (value ?zb) (text (str-cat ?zb))))
   (if (> ?rem 0)
      then (bind ?z (/ (round (* 100 (/ ?n ?rem))) 100.0))
           (assert (derived (name z) (value ?z) (text (str-cat ?z))))
      else (assert (derived (name z) (value inf) (text "∞")))))

;; --- Состояние потока ---
(defrule C02-sat-stable "z < 0,8 — свободный поток, резерв пропускной способности есть"
   (declare (salience 50))
   (derived (name z) (value ?z&:(numberp ?z)&:(< ?z 0.8)))
   =>
   (assert (derived (name saturation) (value stable) (text "свободный"))))

(defrule C03-sat-saturated "0,8 ≤ z ≤ 1,0 — насыщенный поток, движение неустойчиво"
   (declare (salience 50))
   (derived (name z) (value ?z&:(numberp ?z)&:(>= ?z 0.8)&:(<= ?z 1.0)))
   =>
   (assert (derived (name saturation) (value saturated) (text "насыщенный"))))

(defrule C04-sat-overload "z > 1,0 — поток больше пропускной способности, образуется затор"
   (declare (salience 50))
   (derived (name z) (value ?z&:(numberp ?z)&:(> ?z 1.0)))
   =>
   (assert (derived (name saturation) (value overload) (text "затор"))))

(defrule C05-sat-blocked "Остаточная пропускная способность равна нулю — движение остановлено"
   (declare (salience 50))
   (derived (name z) (value inf))
   =>
   (assert (derived (name saturation) (value blocked) (text "движение остановлено"))))

;; --- Очередь ---
(defrule C06-queue-overload "При z > 1 очередь растёт со скоростью N − P; длина = ТС × 7,5 м / число полос"
   (declare (salience 50))
   (derived (name z) (value ?z&:(numberp ?z)&:(> ?z 1.0)))
   (input (name intensity) (value ?n))
   (input (name lanes-total) (value ?lt))
   (derived (name cap-rem) (value ?p))
   (derived (name hours) (value ?h))
   =>
   (bind ?km (/ (round (* 10 (/ (* (- ?n ?p) ?h 7.5) (* 1000 ?lt)))) 10.0))
   (assert (derived (name queue-km) (value ?km) (text (str-cat ?km " км")))))

(defrule C07-queue-blocked "При полном перекрытии без объезда в очередь встаёт весь поток N × t"
   (declare (salience 50))
   (derived (name z) (value inf))
   (input (name intensity) (value ?n))
   (input (name lanes-total) (value ?lt))
   (derived (name hours) (value ?h))
   =>
   (bind ?km (/ (round (* 10 (/ (* ?n ?h 7.5) (* 1000 ?lt)))) 10.0))
   (assert (derived (name queue-km) (value ?km) (text (str-cat ?km " км без объезда")))))
