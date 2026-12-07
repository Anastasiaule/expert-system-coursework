;;; 30_assessment.clp — оценка ситуации: риск, влияние, перераспределение (салиентность 45–35)

;; --- Риск вторичных ДТП ---
(defrule A01-risk-weather "Гололёд или снегопад: высокий риск столкновений в хвосте очереди"
   (declare (salience 44))
   (input (name weather) (value ice|snow))
   =>
   (assert (derived (name risk) (value high) (text "высокий"))))

(defrule A02-risk-night "Ночью препятствие на проезжей части плохо различимо: высокий риск"
   (declare (salience 44))
   (input (name period) (value night))
   (derived (name blockage) (value partial|full))
   =>
   (assert (derived (name risk) (value high) (text "высокий"))))

(defrule A03-risk-normal "Факторов повышенного риска вторичных ДТП нет"
   (declare (salience 42))
   (not (derived (name risk)))
   =>
   (assert (derived (name risk) (value normal) (text "обычный"))))

;; --- Влияние на поток ---
(defrule A04-impact-critical "Затор или перекрытие в час пик дольше 30 минут — критическое влияние"
   (declare (salience 40))
   (derived (name saturation) (value overload|blocked))
   (input (name period) (value peak))
   (input (name duration) (value medium|long))
   =>
   (assert (derived (name impact) (value critical) (text "критическое"))))

(defrule A05-impact-high "Затор или перекрытие направления — высокое влияние"
   (declare (salience 39))
   (derived (name saturation) (value overload|blocked))
   (not (derived (name impact)))
   =>
   (assert (derived (name impact) (value high) (text "высокое"))))

(defrule A06-impact-medium "Насыщенный поток — среднее влияние"
   (declare (salience 38))
   (derived (name saturation) (value saturated))
   (not (derived (name impact)))
   =>
   (assert (derived (name impact) (value medium) (text "среднее"))))

(defrule A07-impact-low "Свободный поток — низкое влияние"
   (declare (salience 37))
   (derived (name saturation) (value stable))
   (not (derived (name impact)))
   =>
   (assert (derived (name impact) (value low) (text "низкое"))))

;; --- Перераспределение потока ---
(defrule A08-detour-needed "Высокое влияние и есть альтернативный маршрут — поток направляется в объезд"
   (declare (salience 35))
   (derived (name impact) (value high|critical))
   (input (name detour) (value yes))
   (input (name event) (value ~emergency))
   =>
   (assert (derived (name redistribution) (value detour) (text "объезд"))))

(defrule A09-no-detour "Высокое влияние, но объезда нет — поток пропускается через зону события"
   (declare (salience 35))
   (derived (name impact) (value high|critical))
   (input (name detour) (value no))
   (input (name event) (value ~emergency))
   =>
   (assert (derived (name redistribution) (value none) (text "объезд невозможен"))))
