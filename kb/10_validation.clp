;;; 10_validation.clp — контроль корректности исходных данных (салиентность 100)

(defrule V01-blocked-gt-total "Заблокированных полос больше, чем полос в направлении — ввод некорректен"
   (declare (salience 100))
   (input (name lanes-total) (value ?t))
   (input (name lanes-blocked) (value ?b&:(> ?b ?t)))
   =>
   (assert (message (level error)
      (text (str-cat "Заблокировано полос (" ?b ") больше, чем полос в направлении (" ?t "). Вывод остановлен."))))
   (halt))

(defrule V02-negative-intensity "Интенсивность движения не может быть отрицательной"
   (declare (salience 100))
   (input (name intensity) (value ?n&:(< ?n 0)))
   =>
   (assert (message (level error) (text "Интенсивность движения не может быть отрицательной. Вывод остановлен.")))
   (halt))
